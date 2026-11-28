#include <napi/native_api.h>
#include <unicode/ubrk.h>
#include <memory>
#include <string>

// ICU and ArkTS both use UTF-16 offsets. Return boundaries, not new text:
// the caller always extracts exactly what the reader selected.
napi_value WordSpans(napi_env env, napi_callback_info info) {
    napi_value result;
    if (napi_create_array(env, &result) != napi_ok) return nullptr;
    napi_value arg;
    size_t count = 1, n = 0;
    if (napi_get_cb_info(env, info, &count, &arg, nullptr, nullptr) != napi_ok || count != 1 ||
        napi_get_value_string_utf16(env, arg, nullptr, 0, &n) != napi_ok || !n || n > INT32_MAX) return result;
    std::u16string text(n + 1, u'\0');
    if (napi_get_value_string_utf16(env, arg, text.data(), text.size(), &n) != napi_ok) return result;
    UErrorCode status = U_ZERO_ERROR;
    std::unique_ptr<UBreakIterator, decltype(&ubrk_close)> cursor(
        ubrk_open(UBRK_WORD, "zh_CN", reinterpret_cast<const UChar*>(text.data()), n, &status), ubrk_close);
    if (U_FAILURE(status) || !cursor) return result;
    uint32_t index = 0;
    int32_t start = ubrk_first(cursor.get());
    for (int32_t end; (end = ubrk_next(cursor.get())) != UBRK_DONE; start = end) {
        if (ubrk_getRuleStatus(cursor.get()) < UBRK_WORD_LETTER) continue;
        for (int32_t value : {start, end}) {
            napi_value pos;
            if (napi_create_int32(env, value, &pos) != napi_ok ||
                napi_set_element(env, result, index++, pos) != napi_ok) return nullptr;
        }
    }
    return result;
}
