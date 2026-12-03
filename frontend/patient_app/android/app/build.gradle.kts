import java.util.Properties

plugins {
    id("com.android.application")
    id("kotlin-android")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "com.example.medcore"
    compileSdk = flutter.compileSdkVersion
    val preferredNdk = flutter.ndkVersion
    val localPropsFile = rootProject.file("local.properties")
    val sdkDirPath = if (localPropsFile.exists()) {
        Properties().apply {
            localPropsFile.inputStream().use { load(it) }
        }.getProperty("sdk.dir")
    } else {
        null
    }
    ndkVersion = if (sdkDirPath != null && !file("$sdkDirPath/ndk/$preferredNdk/source.properties").exists()) {
        val installedNdks = file("$sdkDirPath/ndk")
            .listFiles()
            ?.filter { it.isDirectory && file("${it.absolutePath}/source.properties").exists() }
            ?.map { it.name }
            ?.sorted()
            .orEmpty()
        installedNdks.lastOrNull { it.startsWith("28.") }
            ?: installedNdks.lastOrNull()
            ?: preferredNdk
    } else {
        preferredNdk
    }

    compileOptions {
        isCoreLibraryDesugaringEnabled = true
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "com.example.medcore"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    buildTypes {
        release {
            // TODO: Add your own signing config for the release build.
            // Signing with the debug keys for now, so `flutter run --release` works.
            signingConfig = signingConfigs.getByName("debug")
        }
    }
}

flutter {
    source = "../.."
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

dependencies {
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.0.3")
}
