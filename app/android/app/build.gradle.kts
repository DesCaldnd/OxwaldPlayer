import java.util.Properties
import java.io.FileInputStream

val unsignedRelease = providers.gradleProperty("oxwaldUnsignedRelease").map(String::toBooleanStrict).orElse(false)
val keystoreProperties = Properties().apply {
    val f = rootProject.file("key.properties")
    require(!unsignedRelease.get() || !f.exists()) { "Unsigned release builds must not use key.properties" }
    if (f.exists()) FileInputStream(f).use(::load)
}

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "com.oxwald.player"
    compileSdk = 36
    ndkVersion = "28.2.13676358"

    // C++ core (mel spectrogram etc.) from /native, built by Gradle for every ABI.
    externalNativeBuild {
        cmake {
            path = file("../../../native/CMakeLists.txt")
            version = "3.22.1"
        }
    }

    buildFeatures {
        resValues = true
    }

    compileOptions {
        isCoreLibraryDesugaringEnabled = true
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
        // flutter_local_notifications (analysis progress notification) needs core library desugaring.
        isCoreLibraryDesugaringEnabled = true
    }

    defaultConfig {
        applicationId = "com.oxwald.player"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = 26
        targetSdk = 36
        // Keep the universal and split APKs on the same OxwaldPass build number.
        // gradle.properties disables Flutter's per-ABI version code offsets.
        versionCode = flutter.versionCode
        versionName = flutter.versionName
        resValue("string", "app_name", "OxwaldPlayer")
        externalNativeBuild {
            cmake {
                arguments += listOf("-DOXW_BUILD_TESTS=OFF", "-DANDROID_STL=c++_static")
            }
        }
    }

    signingConfigs {
        create("release") {
            if (keystoreProperties.isNotEmpty()) {
                storeFile = file(keystoreProperties.getProperty("storeFile"))
                storePassword = keystoreProperties.getProperty("storePassword")
                keyAlias = keystoreProperties.getProperty("keyAlias")
                keyPassword = keystoreProperties.getProperty("keyPassword")
                enableV1Signing = false
                enableV2Signing = true
                enableV3Signing = true
            }
        }
    }

    buildTypes {
        release {
            signingConfig = when {
                unsignedRelease.get() -> null
                keystoreProperties.isNotEmpty() -> signingConfigs.getByName("release")
                else -> signingConfigs.getByName("debug")
            }
            isMinifyEnabled = true
            isShrinkResources = true
            proguardFiles(getDefaultProguardFile("proguard-android-optimize.txt"), "proguard-rules.pro")
        }
        debug {
            applicationIdSuffix = ".debug"
            resValue("string", "app_name", "Oxwald Debug")
        }
    }
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

dependencies {
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")
}

flutter {
    source = "../.."
}

dependencies {
    implementation("androidx.core:core:1.13.1")
    implementation("androidx.credentials:credentials:1.6.0")
    implementation("androidx.credentials:credentials-play-services-auth:1.6.0")
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.5")
}
