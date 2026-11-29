import java.util.Properties

plugins {
    id("com.android.application")
    id("kotlin-android")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

val keystoreProperties = Properties()
val keystorePropertiesFile = rootProject.file("key.properties")
if (keystorePropertiesFile.exists()) {
    keystorePropertiesFile.inputStream().use(keystoreProperties::load)
}
val releaseRequested = gradle.startParameter.taskNames.any {
    it.contains("release", ignoreCase = true)
}
val allowUnsignedRelease = providers.gradleProperty("kaiweAllowUnsignedRelease")
    .orNull
    ?.toBooleanStrictOrNull() == true
if (releaseRequested && !keystorePropertiesFile.exists() && !allowUnsignedRelease) {
    throw GradleException(
        "Kaiwe release signing is not configured. Add android/key.properties " +
            "and its upload keystore before building a release. For local " +
            "packaging diagnostics only, pass -PkaiweAllowUnsignedRelease=true."
    )
}

android {
    namespace = "com.kaiwe.app"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    kotlinOptions {
        jvmTarget = JavaVersion.VERSION_17.toString()
    }

    defaultConfig {
        applicationId = "com.kaiwe.app"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    packaging {
        jniLibs {
            // These Qualcomm DSP payloads are optional NPU assets and are the
            // only bundled libraries that are not 16 KB page aligned. Kaiwe's
            // current local runtime selects GPU/CPU, so exclude them without
            // removing the LiteRT-LM GPU or CPU engines.
            excludes += setOf(
                "**/libQnnHtpV73Skel.so",
                "**/libQnnHtpV75Skel.so",
                "**/libQnnHtpV79Skel.so",
                "**/libQnnHtpV81Skel.so",
            )
        }
    }

    signingConfigs {
        if (keystorePropertiesFile.exists()) {
            create("release") {
                keyAlias = keystoreProperties.getProperty("keyAlias")
                keyPassword = keystoreProperties.getProperty("keyPassword")
                storeFile = file(keystoreProperties.getProperty("storeFile"))
                storePassword = keystoreProperties.getProperty("storePassword")
            }
        }
    }

    buildTypes {
        release {
            signingConfig = signingConfigs.findByName("release")
        }
    }
}

flutter {
    source = "../.."
}
