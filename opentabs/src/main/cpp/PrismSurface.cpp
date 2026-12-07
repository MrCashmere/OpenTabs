// SPDX-License-Identifier: Apache-2.0
#include "PrismProgram.h"
#include <EGL/egl.h>
#include <GLES3/gl3.h>
#include <native_window/external_window.h>
#include <napi/native_api.h>
#include <array>
#include <atomic>
#include <charconv>
#include <cmath>
#include <memory>
#include <vector>

namespace opentabs {
namespace {
struct Bitmap {
    int columns = 0;
    int rows = 0;
    std::vector<unsigned char> rgba;

    bool Copy(napi_env vm, napi_value buffer, float w, float h)
    {
        if (w < 1 || h < 1 || w > 8192 || h > 2048 || w * h > 4194304 ||
            w != std::floor(w) || h != std::floor(h)) return false;
        columns = static_cast<int>(w);
        rows = static_cast<int>(h);
        void *storage = nullptr;
        size_t bytes = 0;
        if (napi_get_arraybuffer_info(vm, buffer, &storage, &bytes) != napi_ok || !storage ||
            bytes != static_cast<size_t>(columns) * rows * 4) return false;
        const auto *first = static_cast<const unsigned char *>(storage);
        rgba.assign(first, first + bytes);
        return true;
    }
};

struct Submission {
    std::array<float, 17> values{};
    std::array<Bitmap, 2> images;
    bool erase = false;

    bool Decode(napi_env vm, size_t arity, napi_value *arguments)
    {
        if (arity != 1 && arity != 3) return false;
        napi_typedarray_type kind;
        size_t elements = 0, displacement = 0;
        void *raw = nullptr;
        napi_value owner = nullptr;
        if (napi_get_typedarray_info(vm, arguments[0], &kind, &elements, &raw, &owner, &displacement) != napi_ok ||
            !raw || kind != napi_float32_array || elements != values.size()) return false;
        for (size_t k = 0; k < elements; ++k) {
            values[k] = static_cast<float *>(raw)[k];
            if (!std::isfinite(values[k]) || std::abs(values[k]) > 32768) return false;
        }
        if (values[2] <= 0 || values[3] <= 0 || values[6] <= 0 || values[7] <= 0 || values[8] <= 0) return false;
        return arity == 1 || (images[0].Copy(vm, arguments[1], values[12], values[13]) &&
                              images[1].Copy(vm, arguments[2], values[14], values[15]));
    }
};

bool AttachStage(GLuint pipeline, GLenum stage, const char *body)
{
    GLuint unit = glCreateShader(stage);
    if (!unit) return false;
    glShaderSource(unit, 1, &body, nullptr);
    glCompileShader(unit);
    GLint built = GL_FALSE;
    glGetShaderiv(unit, GL_COMPILE_STATUS, &built);
    if (built) glAttachShader(pipeline, unit);
    glDeleteShader(unit);
    return built == GL_TRUE;
}

class Output {
public:
    explicit Output(uint64_t target) : target_(target) {}
    ~Output()
    {
        // The display belongs to the process. This context owns the program and textures.
        if (drawable_) eglDestroySurface(connection_, drawable_);
        if (graphics_) eglDestroyContext(connection_, graphics_);
        if (producer_) OH_NativeWindow_DestroyNativeWindow(producer_);
    }

    bool Present(const Submission &input)
    {
        if (!graphics_ && !Open()) return false;
        if (!eglMakeCurrent(connection_, drawable_, drawable_, graphics_)) return false;
        const bool sent = Render(input) && glGetError() == GL_NO_ERROR && eglSwapBuffers(connection_, drawable_);
        eglMakeCurrent(connection_, EGL_NO_SURFACE, EGL_NO_SURFACE, EGL_NO_CONTEXT);
        return sent;
    }

    std::atomic<bool> occupied{false};

private:
    bool Open()
    {
        if (OH_NativeWindow_CreateNativeWindowFromSurfaceId(target_, &producer_) != 0 || !producer_) return false;
        connection_ = eglGetDisplay(EGL_DEFAULT_DISPLAY);
        if (!connection_ || !eglInitialize(connection_, nullptr, nullptr)) return false;
        const EGLint format[] = {EGL_RENDERABLE_TYPE, EGL_OPENGL_ES3_BIT, EGL_SURFACE_TYPE, EGL_WINDOW_BIT,
            EGL_ALPHA_SIZE, 8, EGL_RED_SIZE, 8, EGL_GREEN_SIZE, 8, EGL_BLUE_SIZE, 8, EGL_NONE};
        EGLint matches = 0;
        EGLConfig choice = nullptr;
        if (!eglChooseConfig(connection_, format, &choice, 1, &matches) || matches < 1) return false;
        drawable_ = eglCreateWindowSurface(connection_, choice, reinterpret_cast<EGLNativeWindowType>(producer_), nullptr);
        if (!drawable_) return false;
        const EGLint attributes[] = {EGL_CONTEXT_CLIENT_VERSION, 3, EGL_NONE};
        graphics_ = eglCreateContext(connection_, choice, EGL_NO_CONTEXT, attributes);
        return graphics_ != EGL_NO_CONTEXT;
    }

    bool Prepare()
    {
        pipeline_ = glCreateProgram();
        if (!pipeline_ || !AttachStage(pipeline_, GL_VERTEX_SHADER, kQuad) ||
            !AttachStage(pipeline_, GL_FRAGMENT_SHADER, kPrism)) return false;
        glLinkProgram(pipeline_);
        GLint linked = GL_FALSE;
        glGetProgramiv(pipeline_, GL_LINK_STATUS, &linked);
        if (!linked) return false;
        glUseProgram(pipeline_);
        glUniform1i(glGetUniformLocation(pipeline_, "lettering"), 1);
        glGenTextures(2, layers_);
        for (int k = 0; k < 2; ++k) {
            glActiveTexture(GL_TEXTURE0 + k);
            glBindTexture(GL_TEXTURE_2D, layers_[k]);
            glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MIN_FILTER, GL_LINEAR);
            glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MAG_FILTER, GL_LINEAR);
            glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_WRAP_S, GL_CLAMP_TO_EDGE);
            glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_WRAP_T, GL_CLAMP_TO_EDGE);
        }
        return true;
    }

    bool Render(const Submission &input)
    {
        if (!pipeline_ && !Prepare()) return false;
        if (input.erase || !input.images[0].rgba.empty()) {
            for (int k = 0; k < 2; ++k) {
                const Bitmap &layer = input.images[k];
                glActiveTexture(GL_TEXTURE0 + k);
                glTexImage2D(GL_TEXTURE_2D, 0, GL_RGBA, input.erase ? 1 : layer.columns,
                    input.erase ? 1 : layer.rows, 0, GL_RGBA, GL_UNSIGNED_BYTE,
                    input.erase ? nullptr : layer.rgba.data());
            }
            populated_ = !input.erase;
        }
        if (input.erase) {
            glClearColor(0, 0, 0, 0);
            glClear(GL_COLOR_BUFFER_BIT);
            return true;
        }
        EGLint horizontal = 0, vertical = 0;
        if (!populated_ || !eglQuerySurface(connection_, drawable_, EGL_WIDTH, &horizontal) ||
            !eglQuerySurface(connection_, drawable_, EGL_HEIGHT, &vertical) || horizontal < 1 || vertical < 1) return false;
        glViewport(0, 0, horizontal, vertical);
        const float *packed = input.values.data();
        glUniform4fv(glGetUniformLocation(pipeline_, "footprint"), 1, packed);
        glUniform4fv(glGetUniformLocation(pipeline_, "mapping"), 1, packed + 4);
        glUniform4fv(glGetUniformLocation(pipeline_, "profile"), 1, packed + 8);
        glUniform1i(glGetUniformLocation(pipeline_, "swapRB"), packed[16] != 0);
        glDrawArrays(GL_TRIANGLES, 0, 3);
        return true;
    }

    uint64_t target_;
    OHNativeWindow *producer_ = nullptr;
    EGLDisplay connection_ = EGL_NO_DISPLAY;
    EGLContext graphics_ = EGL_NO_CONTEXT;
    EGLSurface drawable_ = EGL_NO_SURFACE;
    GLuint pipeline_ = 0;
    GLuint layers_[2] = {};
    bool populated_ = false;
};

using Port = std::shared_ptr<Output>;
constexpr napi_type_tag kPortId{0x708c29eca73148deULL, 0xba736e744a4c627eULL};

struct Request {
    Submission input;
    Port destination;
    napi_async_work operation = nullptr;
    napi_deferred reply = nullptr;
    bool delivered = false;
};

void Rasterize(napi_env, void *payload)
{
    auto &job = *static_cast<Request *>(payload);
    job.delivered = job.destination->Present(job.input);
}

void Respond(napi_env vm, napi_status status, void *payload)
{
    std::unique_ptr<Request> job(static_cast<Request *>(payload));
    job->destination->occupied = false;
    napi_value result = nullptr;
    napi_get_boolean(vm, status == napi_ok && job->delivered, &result);
    napi_resolve_deferred(vm, job->reply, result);
    napi_delete_async_work(vm, job->operation);
}

enum class Command { Paint, Reset, Detach };

template<Command verb>
napi_value Dispatch(napi_env vm, napi_callback_info details)
{
    size_t arity = 3;
    napi_value arguments[3] = {}, receiver = nullptr;
    void *wrapped = nullptr;
    bool valid = false;
    if (napi_get_cb_info(vm, details, &arity, arguments, &receiver, nullptr) != napi_ok ||
        napi_check_object_type_tag(vm, receiver, &kPortId, &valid) != napi_ok || !valid ||
        napi_unwrap(vm, receiver, &wrapped) != napi_ok || !wrapped) return nullptr;
    auto &port = *static_cast<Port *>(wrapped);
    if constexpr (verb == Command::Detach) {
        port.reset();
        return nullptr;
    }
    auto job = std::make_unique<Request>();
    job->input.erase = verb == Command::Reset;
    if (!port || (!job->input.erase && !job->input.Decode(vm, arity, arguments)) || port->occupied.exchange(true)) {
        napi_throw_error(vm, nullptr, "###");
        return nullptr;
    }
    job->destination = port;
    napi_value resource = nullptr, future = nullptr;
    if (napi_create_promise(vm, &job->reply, &future) != napi_ok ||
        napi_create_string_utf8(vm, "OpenTabsPrism", NAPI_AUTO_LENGTH, &resource) != napi_ok ||
        napi_create_async_work(vm, nullptr, resource, Rasterize, Respond, job.get(), &job->operation) != napi_ok ||
        napi_queue_async_work(vm, job->operation) != napi_ok) {
        port->occupied = false;
        if (job->operation) napi_delete_async_work(vm, job->operation);
        napi_throw_error(vm, nullptr, "###");
        return nullptr;
    }
    job.release();
    return future;
}

napi_value Connect(napi_env vm, napi_callback_info details)
{
    char digits[32] = {};
    size_t arity = 1, used = 0;
    napi_value argument = nullptr, instance = nullptr;
    if (napi_get_cb_info(vm, details, &arity, &argument, nullptr, nullptr) != napi_ok || arity != 1 ||
        napi_get_value_string_utf8(vm, argument, digits, sizeof(digits), &used) != napi_ok) return nullptr;
    uint64_t target = 0;
    auto parsed = std::from_chars(digits, digits + used, target);
    if (parsed.ec != std::errc{} || parsed.ptr != digits + used || target == 0) return nullptr;
    auto port = std::make_unique<Port>(std::make_shared<Output>(target));
    napi_property_descriptor api[] = {
        {"paint", nullptr, Dispatch<Command::Paint>, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"reset", nullptr, Dispatch<Command::Reset>, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"detach", nullptr, Dispatch<Command::Detach>, nullptr, nullptr, nullptr, napi_default, nullptr}
    };
    if (napi_create_object(vm, &instance) != napi_ok ||
        napi_type_tag_object(vm, instance, &kPortId) != napi_ok ||
        napi_define_properties(vm, instance, 3, api) != napi_ok ||
        napi_wrap(vm, instance, port.get(), [](napi_env, void *opaque, void *) {
            delete static_cast<Port *>(opaque);
        }, nullptr, nullptr) != napi_ok) return nullptr;
    port.release();
    return instance;
}

napi_value Register(napi_env vm, napi_value module)
{
    napi_property_descriptor api = {"connect", nullptr, Connect, nullptr, nullptr, nullptr, napi_default, nullptr};
    napi_define_properties(vm, module, 1, &api);
    return module;
}
} // namespace
} // namespace opentabs

NAPI_MODULE(opentabs_prism, opentabs::Register)
