import java.util.Base64
import java.util.Properties

plugins {
    id("com.android.application")
    id("kotlin-android")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// FirebaseInitProvider runs before Flutter when FCM starts a stopped process.
// Use the very same client settings as Firebase.initializeApp in Dart.
val firebaseResources = mapOf(
    "FIREBASE_APP_ID" to "google_app_id",
    "FIREBASE_API_KEY" to "google_api_key",
    "FIREBASE_MESSAGING_SENDER_ID" to "gcm_defaultSenderId",
    "FIREBASE_PROJECT_ID" to "project_id",
)
val firebaseDefines = providers.gradleProperty("dart-defines").orNull.orEmpty()
    .split(',').filter { it.isNotBlank() }.mapNotNull { encoded ->
        val pair = String(Base64.getDecoder().decode(encoded), Charsets.UTF_8)
        val resource = firebaseResources[pair.substringBefore('=')] ?: return@mapNotNull null
        val value = pair.substringAfter('=', "")
        if (value.isBlank()) null else resource to value
    }.toMap()
require(firebaseDefines.isEmpty() || firebaseDefines.size == firebaseResources.size) {
    "Incomplete Firebase Android configuration. Supply all four FIREBASE_* client settings."
}

// Local key.properties uses paths relative to android/app. In CI the
// workflow supplies an absolute path to a temporary keystore.
val localKeysFile = rootProject.file("key.properties")
val localKeys = Properties().apply {
    if (localKeysFile.isFile) localKeysFile.inputStream().use { load(it) }
}
fun signingValue(env: String, key: String): String? =
    (System.getenv(env) ?: localKeys.getProperty(key))?.takeIf { it.isNotBlank() }

val releaseStore = signingValue("ANDROID_KEYSTORE_PATH", "storeFile")?.let { file(it) }
val releaseStorePassword = signingValue("ANDROID_STORE_PASSWORD", "storePassword")
val releaseAlias = signingValue("ANDROID_KEY_ALIAS", "keyAlias")
val releaseKeyPassword = signingValue("ANDROID_KEY_PASSWORD", "keyPassword")
val signingValues = listOf(releaseStore, releaseStorePassword, releaseAlias, releaseKeyPassword)
val onCi = !System.getenv("CI").isNullOrEmpty() || !System.getenv("GITHUB_ACTIONS").isNullOrEmpty()
val localDebugSigning = !onCi && !localKeysFile.exists() && signingValues.all { it == null } &&
    providers.gradleProperty("allowDebugReleaseSigning").orNull == "true"

// Hook the release variant so IDE sync, debug and unit tests work without
// production keys. An incomplete release configuration must never fall back.
val checkReleaseSigning = tasks.register("checkReleaseSigning") {
    val configured = signingValues.all { it != null } && releaseStore?.isFile == true
    val localOnly = localDebugSigning
    doLast {
        if (localOnly) {
            logger.warn("Local debug-signed release. Do not distribute this APK.")
        } else if (!configured) {
            throw GradleException(
                "Release signing requires android/key.properties or ANDROID_KEYSTORE_PATH, " +
                    "ANDROID_STORE_PASSWORD, ANDROID_KEY_ALIAS and ANDROID_KEY_PASSWORD."
            )
        }
    }
}
tasks.matching { it.name == "preReleaseBuild" || it.name == "validateSigningRelease" }
    .configureEach { dependsOn(checkReleaseSigning) }

android {
    namespace = "com.example.teploservice_flutter"
    compileSdk = flutter.compileSdkVersion

    // NDK: по умолчанию тот, что просит Flutter. Версию можно задать
    // снаружи: `-PndkVersion=…` или `ORG_GRADLE_PROJECT_ndkVersion`.
    //
    // ЗАЧЕМ ПЕРЕОПРЕДЕЛЕНИЕ. Сборка релиза на GitHub Actions зависит от
    // загрузки NDK: на v4.2.7 архив приехал битым, и сборка упала ещё
    // на конфигурации Gradle. Основное лечение — повтор с чисткой
    // кэша в workflow; этот параметр оставлен как ручной обход, если
    // загрузка ломается подряд, а в образе есть рабочий NDK.
    //
    // Подставлять предустановленную версию АВТОМАТИЧЕСКИ нельзя: она
    // бывает старее требуемой, и тогда падение лишь меняет причину.
    // Пустое значение игнорируется, локальные сборки не затронуты.
    ndkVersion = (findProperty("ndkVersion") as String?)?.takeIf {
        it.isNotBlank()
    } ?: flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    kotlinOptions {
        jvmTarget = JavaVersion.VERSION_17.toString()
    }

    defaultConfig {
        // Keep the package name of existing installations and Firebase clients.
        applicationId = "com.example.teploservice_flutter"
        firebaseDefines.forEach { (name, value) -> resValue("string", name, value) }
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        create("release") {
            storeFile = releaseStore
            storePassword = releaseStorePassword
            keyAlias = releaseAlias
            keyPassword = releaseKeyPassword
        }
    }

    buildTypes {
        release {
            signingConfig = signingConfigs.getByName(if (localDebugSigning) "debug" else "release")
        }
    }
}

flutter {
    source = "../.."
}
