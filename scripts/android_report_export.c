
#define _POSIX_C_SOURCE 200809L
#include <dlfcn.h>
#include <fcntl.h>
#include <jni.h>
#include <limits.h>
#include <stdio.h>
#include <string.h>
#include <sys/stat.h>
#include <unistd.h>

enum { REPORT_OPENED = 1, REPORT_DOWNLOAD = 2, REPORT_GAME_FILES = 4 };

typedef void *(*SdlGetPointer)(void);
typedef int (*SdlGetSdk)(void);

static int take_error(JNIEnv *env)
{
    if (!(*env)->ExceptionCheck(env)) return 0;
    (*env)->ExceptionClear(env);
    return 1;
}

static void put_string(JNIEnv *env, jobject values, jmethodID put, const char *key, const char *value)
{
    jstring field = (*env)->NewStringUTF(env, key);
    jstring text = (*env)->NewStringUTF(env, value);
    (*env)->CallVoidMethod(env, values, put, field, text);
}

static int write_download(JNIEnv *env, jobject resolver, jobject uri, const char *html, int length)
{
    jclass resolver_class = (*env)->GetObjectClass(env, resolver);
    jmethodID open = (*env)->GetMethodID(env, resolver_class, "openOutputStream",
                                        "(Landroid/net/Uri;)Ljava/io/OutputStream;");
    jobject stream = (*env)->CallObjectMethod(env, resolver, open, uri);
    if (take_error(env) || !stream) return 0;

    jclass stream_class = (*env)->FindClass(env, "java/io/OutputStream");
    jmethodID write = (*env)->GetMethodID(env, stream_class, "write", "([B)V");
    jmethodID close = (*env)->GetMethodID(env, stream_class, "close", "()V");
    jbyteArray bytes = (*env)->NewByteArray(env, length);
    int ok = !take_error(env) && bytes != NULL;
    if (ok) {
        (*env)->SetByteArrayRegion(env, bytes, 0, length, (const jbyte *)html);
        (*env)->CallVoidMethod(env, stream, write, bytes);
        ok = !take_error(env);
    }
    (*env)->CallVoidMethod(env, stream, close);
    return !take_error(env) && ok;
}

static jobject save_download(JNIEnv *env, jobject activity, const char *name, const char *html, int length)
{
    jclass context = (*env)->FindClass(env, "android/content/Context");
    jclass downloads = (*env)->FindClass(env, "android/provider/MediaStore$Downloads");
    if (take_error(env) || !context || !downloads) return NULL;
    jmethodID get_resolver = (*env)->GetMethodID(env, context, "getContentResolver",
                                                "()Landroid/content/ContentResolver;");
    jobject resolver = (*env)->CallObjectMethod(env, activity, get_resolver);
    jmethodID get_uri = (*env)->GetStaticMethodID(env, downloads, "getContentUri",
                                                 "(Ljava/lang/String;)Landroid/net/Uri;");
    jobject collection = (*env)->CallStaticObjectMethod(
        env, downloads, get_uri, (*env)->NewStringUTF(env, "external_primary"));
    if (take_error(env) || !resolver || !collection) return NULL;

    jclass values_class = (*env)->FindClass(env, "android/content/ContentValues");
    jmethodID create = (*env)->GetMethodID(env, values_class, "<init>", "()V");
    jmethodID put = (*env)->GetMethodID(env, values_class, "put", "(Ljava/lang/String;Ljava/lang/String;)V");
    jobject values = (*env)->NewObject(env, values_class, create);
    put_string(env, values, put, "_display_name", name);
    put_string(env, values, put, "mime_type", "text/html");
    put_string(env, values, put, "relative_path", "Download/BalatroCoop");
    put_string(env, values, put, "is_pending", "1");
    if (take_error(env)) return NULL;

    jclass resolver_class = (*env)->GetObjectClass(env, resolver);
    jmethodID insert = (*env)->GetMethodID(env, resolver_class, "insert",
                                          "(Landroid/net/Uri;Landroid/content/ContentValues;)Landroid/net/Uri;");
    jobject uri = (*env)->CallObjectMethod(env, resolver, insert, collection, values);
    if (take_error(env) || !uri) return NULL;

    if (write_download(env, resolver, uri, html, length)) {
        jobject published = (*env)->NewObject(env, values_class, create);
        put_string(env, published, put, "is_pending", "0");
        jmethodID update = (*env)->GetMethodID(env, resolver_class, "update",
            "(Landroid/net/Uri;Landroid/content/ContentValues;Ljava/lang/String;[Ljava/lang/String;)I");
        jint count = (*env)->CallIntMethod(env, resolver, update, uri, published, NULL, NULL);
        if (!take_error(env) && count > 0) return uri;
    }

    jmethodID remove = (*env)->GetMethodID(env, resolver_class, "delete",
        "(Landroid/net/Uri;Ljava/lang/String;[Ljava/lang/String;)I");
    (*env)->CallIntMethod(env, resolver, remove, uri, NULL, NULL);
    take_error(env);
    return NULL;
}

static jobject save_game_document(JNIEnv *env, jobject activity, const char *name, const char *html,
                                 int length, int *saved)
{
    jclass context = (*env)->FindClass(env, "android/content/Context");
    jmethodID get_directory = (*env)->GetMethodID(env, context, "getExternalFilesDir",
                                                  "(Ljava/lang/String;)Ljava/io/File;");
    jobject base = (*env)->CallObjectMethod(env, activity, get_directory, NULL);
    if (take_error(env) || !base) return NULL;
    jclass file_class = (*env)->FindClass(env, "java/io/File");
    jmethodID get_path = (*env)->GetMethodID(env, file_class, "getAbsolutePath", "()Ljava/lang/String;");
    jstring path = (jstring)(*env)->CallObjectMethod(env, base, get_path);
    if (take_error(env) || !path) return NULL;

    const char *base_path = (*env)->GetStringUTFChars(env, path, NULL);
    if (!base_path) return NULL;
    char directory[PATH_MAX];
    int size = snprintf(directory, sizeof(directory), "%s/reports", base_path);
    (*env)->ReleaseStringUTFChars(env, path, base_path);
    if (size < 0 || (size_t)size >= sizeof(directory)) return NULL;
    mkdir(directory, 0700);

    char full_path[PATH_MAX];
    size = snprintf(full_path, sizeof(full_path), "%s/%s", directory, name);
    if (size < 0 || (size_t)size >= sizeof(full_path)) return NULL;
    int descriptor = open(full_path, O_WRONLY | O_CREAT | O_EXCL, 0600);
    if (descriptor < 0) return NULL;
    FILE *file = fdopen(descriptor, "wb");
    if (!file) {
        close(descriptor);
        unlink(full_path);
        return NULL;
    }

    int ok = fwrite(html, 1, (size_t)length, file) == (size_t)length;
    if (fclose(file) != 0 || !ok) {
        unlink(full_path);
        return NULL;
    }
    *saved = REPORT_GAME_FILES;

    jmethodID get_package = (*env)->GetMethodID(env, context, "getPackageName", "()Ljava/lang/String;");
    jstring package = (jstring)(*env)->CallObjectMethod(env, activity, get_package);
    if (take_error(env) || !package) return NULL;
    const char *package_name = (*env)->GetStringUTFChars(env, package, NULL);
    if (!package_name) return NULL;
    char authority[256], document[128];
    int authority_size = snprintf(authority, sizeof(authority), "%s.saves", package_name);
    (*env)->ReleaseStringUTFChars(env, package, package_name);
    int document_size = snprintf(document, sizeof(document), "root:reports/%s", name);
    if (authority_size < 0 || (size_t)authority_size >= sizeof(authority) ||
        document_size < 0 || (size_t)document_size >= sizeof(document)) return NULL;

    jclass docs = (*env)->FindClass(env, "android/provider/DocumentsContract");
    jmethodID build = (*env)->GetStaticMethodID(env, docs, "buildDocumentUri",
        "(Ljava/lang/String;Ljava/lang/String;)Landroid/net/Uri;");
    jobject uri = (*env)->CallStaticObjectMethod(
        env, docs, build, (*env)->NewStringUTF(env, authority), (*env)->NewStringUTF(env, document));
    return take_error(env) ? NULL : uri;
}

static int open_report(JNIEnv *env, jobject activity, jobject uri)
{
    jclass intent_class = (*env)->FindClass(env, "android/content/Intent");
    jmethodID create = (*env)->GetMethodID(env, intent_class, "<init>", "(Ljava/lang/String;)V");
    jobject intent = (*env)->NewObject(env, intent_class, create,
                                       (*env)->NewStringUTF(env, "android.intent.action.VIEW"));
    jmethodID set_data = (*env)->GetMethodID(env, intent_class, "setDataAndType",
                                            "(Landroid/net/Uri;Ljava/lang/String;)Landroid/content/Intent;");
    (*env)->CallObjectMethod(env, intent, set_data, uri, (*env)->NewStringUTF(env, "text/html"));
    jmethodID flags = (*env)->GetMethodID(env, intent_class, "addFlags", "(I)Landroid/content/Intent;");
    const jint grant_read_uri_permission = 1;
    (*env)->CallObjectMethod(env, intent, flags, grant_read_uri_permission);

    jclass context = (*env)->FindClass(env, "android/content/Context");
    jmethodID start = (*env)->GetMethodID(env, context, "startActivity", "(Landroid/content/Intent;)V");
    if (take_error(env)) return 0;
    (*env)->CallVoidMethod(env, activity, start, intent);
    return !take_error(env);
}

__attribute__((visibility("default")))
int bcoop_publish_report(const char *name, const char *html, int length)
{
    if (!name || !html || length <= 0) return 0;
    size_t size = strlen(name);
    if (size < 17 || size >= 64 || strncmp(name, "BalatroCoop-", 12) != 0
        || strcmp(name + size - 5, ".html") != 0
        || strspn(name, "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-.") != size) return 0;

    void *library = dlopen("liblove.so", RTLD_NOW);
    if (!library) return 0;
    SdlGetPointer get_env = (SdlGetPointer)dlsym(library, "SDL_AndroidGetJNIEnv");
    SdlGetPointer get_activity = (SdlGetPointer)dlsym(library, "SDL_AndroidGetActivity");
    SdlGetSdk get_sdk = (SdlGetSdk)dlsym(library, "SDL_GetAndroidSDKVersion");
    JNIEnv *env = get_env ? get_env() : NULL;
    int status = 0;
    if (env && get_activity && (*env)->PushLocalFrame(env, 64) == JNI_OK) {
        jobject activity = get_activity();
        if (activity) {
            jobject uri = NULL;
            if (get_sdk && get_sdk() >= 29) {
                uri = save_download(env, activity, name, html, length);
                if (uri) status = REPORT_DOWNLOAD;
            }
            if (!uri) uri = save_game_document(env, activity, name, html, length, &status);
            if (uri && open_report(env, activity, uri)) status |= REPORT_OPENED;
        }
        (*env)->PopLocalFrame(env, NULL);
    }
    if (env) take_error(env);
    dlclose(library);
    return status;
}
