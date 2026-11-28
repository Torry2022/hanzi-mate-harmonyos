#include <napi/native_api.h>
#include <memory>
#include <sstream>
#include <string>
#ifdef READER_HAS_MNN
#include <llm/llm.hpp>
#endif

napi_value WordSpans(napi_env env, napi_callback_info info);
namespace {
napi_value Available(napi_env env, napi_callback_info) {
    napi_value out;
#ifdef READER_HAS_MNN
    napi_get_boolean(env, true, &out);
#else
    napi_get_boolean(env, false, &out);
#endif
    return out;
}
#ifdef READER_HAS_MNN
std::string Text(napi_env env, napi_value v) {
    size_t n = 0;
    if (napi_get_value_string_utf8(env, v, nullptr, 0, &n) != napi_ok || !n || n > 8192) return {};
    std::string s(n + 1, '\0');
    if (napi_get_value_string_utf8(env, v, s.data(), s.size(), &n) != napi_ok) return {};
    s.resize(n);
    return s;
}
#endif
napi_value Explain(napi_env env, napi_callback_info info) {
#ifdef READER_HAS_MNN
    size_t count = 3;
    napi_value args[3];
    if (napi_get_cb_info(env, info, &count, args, nullptr, nullptr) != napi_ok || count != 3) return nullptr;
    const auto path = Text(env,args[0]), source = Text(env,args[1]);
    if (!path.empty() && !source.empty()) {
        using namespace MNN::Transformer;
        std::unique_ptr<Llm> model(Llm::createLLM(path));
        if (model) {
            model->set_config(R"({"backend_type":"cpu","thread_num":2,"timeout_ms":75000,"sampler_type":"greedy","use_template":true,"jinja":{"context":{"enable_thinking":false}}})");
            if (model->load()) {
                std::ostringstream output;
                const auto glossary = Text(env, args[2]);
                const std::string instruction = "你在向一位成年人读告示。把书面用词换成口语，其他事实不要改。只给改写后的告示。";
                model->response(ChatMessages{{"system", instruction + (glossary.empty() ? "" : "可参考的词义：" + glossary)},
                    {"user", "请把这段话换成容易听懂的说法：「" + source + "」"}}, &output, "", 96);
                const auto s = output.str();
                napi_value out;
                const auto* context = model->getContext();
                if (context && context->status == LlmStatus::NORMAL_FINISHED && !s.empty() &&
                    napi_create_string_utf8(env,s.data(),s.size(),&out)==napi_ok) return out;
                napi_throw_error(env, nullptr, "Generation incomplete");
                return nullptr;
            }
        }
    }
#endif
    napi_throw_error(env,nullptr,"Local text model unavailable");
    return nullptr;
}
napi_value Init(napi_env env, napi_value exports) {
    napi_property_descriptor f[] = {{"available",nullptr,Available,nullptr,nullptr,nullptr,napi_default,nullptr},
        {"explain",nullptr,Explain,nullptr,nullptr,nullptr,napi_default,nullptr},
        {"wordSpans",nullptr,WordSpans,nullptr,nullptr,nullptr,napi_default,nullptr}};
    return napi_define_properties(env,exports,sizeof(f)/sizeof(f[0]),f)==napi_ok ? exports : nullptr;
}
napi_module module = {1,0,nullptr,Init,"reader_model",nullptr,{0}};
}
extern "C" __attribute__((constructor)) void RegisterReaderModel() { napi_module_register(&module); }
