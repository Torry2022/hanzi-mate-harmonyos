#include <napi/native_api.h>
#include <atomic>
#include <memory>
#include <sstream>
#include <string>
#ifdef READER_HAS_MNN
#include <llm/llm.hpp>
#endif

napi_value WordSpans(napi_env env, napi_callback_info info);
namespace {
std::atomic<uint32_t> generationEpoch{0};
// Read-only phase probe for device diagnostics; no prompt or token is exposed.
std::atomic<bool> inDecode{false};
struct DecodePhase {
    DecodePhase() { inDecode.store(true); }
    ~DecodePhase() { inDecode.store(false); }
};
napi_value Decoding(napi_env env, napi_callback_info) {
    napi_value out;
    return napi_get_boolean(env,inDecode.load(),&out) == napi_ok ? out : nullptr;
}
napi_value Ticket(napi_env env, napi_callback_info info) {
    size_t count = 1;
    napi_value arg, out;
    bool cancel = false;
    if (napi_get_cb_info(env, info, &count, &arg, nullptr, nullptr) != napi_ok || count != 1 ||
        napi_get_value_bool(env,arg,&cancel) != napi_ok) return nullptr;
    const auto value = cancel ? generationEpoch.fetch_add(1) + 1 : generationEpoch.load();
    return napi_create_uint32(env,value,&out) == napi_ok ? out : nullptr;
}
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
    size_t count = 4;
    napi_value args[4];
    uint32_t ticket;
    if (napi_get_cb_info(env, info, &count, args, nullptr, nullptr) != napi_ok || count != 4 ||
        napi_get_value_uint32(env,args[3],&ticket) != napi_ok) return nullptr;
    auto cancelled = [&]() {
        if (generationEpoch.load() == ticket) return false;
        napi_throw_error(env,nullptr,"Explanation cancelled");
        return true;
    };
    if (cancelled()) return nullptr;
    const auto path = Text(env,args[0]), system = Text(env,args[1]), user = Text(env,args[2]);
    if (!path.empty() && !system.empty() && !user.empty()) {
        using namespace MNN::Transformer;
        std::unique_ptr<Llm> model(Llm::createLLM(path));
        if (model) {
            model->set_config(R"({"backend_type":"cpu","thread_num":2,"timeout_ms":75000,"sampler_type":"greedy","use_template":true,"jinja":{"context":{"enable_thinking":false}}})");
            if (model->load()) {
                if (cancelled()) return nullptr;
                std::ostringstream output;
                const ChatMessages messages{{"system", system}, {"user", user}};
                // MNN can fall back to concatenating message bodies when no chat
                // template is available. Don't treat that as a formatted request.
                const auto prompt = model->apply_chat_template(messages);
                if (prompt.empty() || prompt == system + user) {
                    napi_throw_error(env, nullptr, "Chat template unavailable");
                    return nullptr;
                }
                model->response(messages, &output, "", 2);
                DecodePhase phase;
                // Only the inference thread touches the model. Yield between
                // pairs of tokens, without resetting the KV cache or time budget.
                for (int generated = 2; generated < 96; generated += 2) {
                    if (cancelled()) return nullptr;
                    if (model->getContext()->status != LlmStatus::MAX_TOKENS_FINISHED) break;
                    model->generate(2);
                }
                if (cancelled()) return nullptr;
                const auto s = output.str();
                napi_value out;
                const auto* context = model->getContext();
                if (context && context->status == LlmStatus::NORMAL_FINISHED && !s.empty() &&
                    napi_create_string_utf8(env,s.data(),s.size(),&out)==napi_ok) return out;
                const char* reason = context && context->status == LlmStatus::TIMEOUT ? "Generation timed out" :
                    context && context->status == LlmStatus::MAX_TOKENS_FINISHED ? "Generation reached token limit" :
                    "Generation incomplete";
                napi_throw_error(env, nullptr, reason);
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
        {"ticket",nullptr,Ticket,nullptr,nullptr,nullptr,napi_default,nullptr},
        {"decoding",nullptr,Decoding,nullptr,nullptr,nullptr,napi_default,nullptr},
        {"explain",nullptr,Explain,nullptr,nullptr,nullptr,napi_default,nullptr},
        {"wordSpans",nullptr,WordSpans,nullptr,nullptr,nullptr,napi_default,nullptr}};
    return napi_define_properties(env,exports,sizeof(f)/sizeof(f[0]),f)==napi_ok ? exports : nullptr;
}
napi_module module = {1,0,nullptr,Init,"reader_model",nullptr,{0}};
}
extern "C" __attribute__((constructor)) void RegisterReaderModel() { napi_module_register(&module); }
