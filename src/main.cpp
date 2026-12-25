// Modul Zygisk: hanya aktif di aplikasi Pengaturan (com.android.settings).
// Tugasnya: ambil patch.dex dari folder modul (lewat companion root), lalu jalankan Patch.start() di proses Pengaturan.
#include <jni.h>
#include <unistd.h>
#include <cstdio>
#include <cstring>
#include <cstdint>
#include <string>
#include <vector>
#include "zygisk.hpp"

using zygisk::Api;
using zygisk::AppSpecializeArgs;

static const char *kDexPath = "/data/adb/modules/kaa_spoofer/zygisk/patch.dex";
static const char *kTarget = "com.android.settings";

static bool readAll(int fd, void *buf, size_t n) {
    char *p = static_cast<char *>(buf);
    size_t got = 0;
    while (got < n) {
        ssize_t r = read(fd, p + got, n - got);
        if (r <= 0) return false;
        got += static_cast<size_t>(r);
    }
    return true;
}

static bool writeAll(int fd, const void *buf, size_t n) {
    const char *p = static_cast<const char *>(buf);
    size_t sent = 0;
    while (sent < n) {
        ssize_t w = write(fd, p + sent, n - sent);
        if (w <= 0) return false;
        sent += static_cast<size_t>(w);
    }
    return true;
}

// Berjalan sebagai root di luar proses app: baca dex lalu kirim ke app.
static void companion_handler(int fd) {
    std::vector<char> data;
    FILE *f = fopen(kDexPath, "rb");
    if (f) {
        char tmp[8192];
        size_t r;
        while ((r = fread(tmp, 1, sizeof(tmp), f)) > 0) data.insert(data.end(), tmp, tmp + r);
        fclose(f);
    }
    int32_t size = static_cast<int32_t>(data.size());
    writeAll(fd, &size, sizeof(size));
    if (size > 0) writeAll(fd, data.data(), data.size());
}

REGISTER_ZYGISK_COMPANION(companion_handler)

class KaaCpuModule : public zygisk::ModuleBase {
public:
    void onLoad(Api *api, JNIEnv *env) override {
        api_ = api;
        env_ = env;
    }

    void preAppSpecialize(AppSpecializeArgs *args) override {
        wanted_ = false;
        if (args->nice_name) {
            const char *name = env_->GetStringUTFChars(args->nice_name, nullptr);
            if (name) {
                wanted_ = strcmp(name, kTarget) == 0;
                env_->ReleaseStringUTFChars(args->nice_name, name);
            }
        }
        if (!wanted_) api_->setOption(zygisk::DLCLOSE_MODULE_LIBRARY);
    }

    void postAppSpecialize(const AppSpecializeArgs *) override {
        if (!wanted_) return;
        int fd = api_->connectCompanion();
        if (fd < 0) return;
        int32_t size = 0;
        bool ok = readAll(fd, &size, sizeof(size)) && size > 0;
        std::vector<char> data;
        if (ok) {
            data.resize(static_cast<size_t>(size));
            ok = readAll(fd, data.data(), data.size());
        }
        close(fd);
        if (ok) loadPatch(data);
    }

private:
    void clearException() {
        if (env_->ExceptionCheck()) env_->ExceptionClear();
    }

    void loadPatch(std::vector<char> &data) {
        JNIEnv *env = env_;
        jsize len = static_cast<jsize>(data.size());
        jbyteArray arr = env->NewByteArray(len);
        if (!arr) return;
        env->SetByteArrayRegion(arr, 0, len, reinterpret_cast<const jbyte *>(data.data()));

        jclass bbCls = env->FindClass("java/nio/ByteBuffer");
        jmethodID wrap = env->GetStaticMethodID(bbCls, "wrap", "([B)Ljava/nio/ByteBuffer;");
        jobject buf = env->CallStaticObjectMethod(bbCls, wrap, arr);
        clearException();
        if (!buf) return;

        jclass clCls = env->FindClass("java/lang/ClassLoader");
        jmethodID getSys = env->GetStaticMethodID(clCls, "getSystemClassLoader", "()Ljava/lang/ClassLoader;");
        jobject parent = env->CallStaticObjectMethod(clCls, getSys);
        clearException();

        jclass dlCls = env->FindClass("dalvik/system/InMemoryDexClassLoader");
        clearException();
        if (!dlCls) return;
        jmethodID ctor = env->GetMethodID(dlCls, "<init>", "(Ljava/nio/ByteBuffer;Ljava/lang/ClassLoader;)V");
        jobject loader = env->NewObject(dlCls, ctor, buf, parent);
        clearException();
        if (!loader) return;

        jmethodID loadClass = env->GetMethodID(clCls, "loadClass", "(Ljava/lang/String;)Ljava/lang/Class;");
        jstring cname = env->NewStringUTF("com.kaa.cpupatch.Patch");
        jclass patchCls = static_cast<jclass>(env->CallObjectMethod(loader, loadClass, cname));
        clearException();
        if (!patchCls) return;

        jmethodID start = env->GetStaticMethodID(patchCls, "start", "()V");
        clearException();
        if (!start) return;
        env->CallStaticVoidMethod(patchCls, start);
        clearException();
    }

    Api *api_ = nullptr;
    JNIEnv *env_ = nullptr;
    bool wanted_ = false;
};

REGISTER_ZYGISK_MODULE(KaaCpuModule)
