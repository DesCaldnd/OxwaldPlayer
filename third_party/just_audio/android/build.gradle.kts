group = "com.ryanheise.just_audio"
version = "1.0"
val args = listOf("-Xlint:deprecation", "-Xlint:unchecked")
val ffmpegNdkVersion = "28.2.13676358"
val ffmpegOutput = layout.buildDirectory.dir("generated/media3-ffmpeg")

buildscript {
    // Uncomment when moving to Kotlin
    // val kotlinVersion = "2.3.20"
    val agpVersion = "9.0.1"
    repositories {
        google()
        mavenCentral()
    }

    dependencies {
        classpath("com.android.tools.build:gradle:$agpVersion")
        // Uncomment when moving to Kotlin
        // classpath("org.jetbrains.kotlin:kotlin-gradle-plugin:$kotlinVersion")
    }
}

allprojects {
    repositories {
        google()
        mavenCentral()
    }
}

plugins {
    id("com.android.library")
}

tasks.withType<JavaCompile>().configureEach {
    options.compilerArgs.addAll(args)
}

// Uncomment when moving to Kotlin
// val agpMajor = com.android.Version.ANDROID_GRADLE_PLUGIN_VERSION.substringBefore('.').toInt()
// if (agpMajor < 9) {
//    apply(plugin = "org.jetbrains.kotlin.android")
// }

android {
    namespace = "com.ryanheise.just_audio"
    compileSdk = 35
    ndkVersion = ffmpegNdkVersion

    defaultConfig {
        minSdk = 16
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    // Uncomment when moving to Kotlin
    // sourceSets {
    //     getByName("main") {
    //         java.srcDirs("src/main/kotlin")
    //     }
    //     getByName("test") {
    //         java.srcDirs("src/test/kotlin")
    //     }
    // }

    lint {
        disable += listOf("AndroidGradlePluginVersion", "InvalidPackage", "GradleDependency", "NewerVersionAvailable")
    }
}

abstract class BuildMedia3Ffmpeg : Exec() {
    @get:OutputDirectory abstract val javaOutput: DirectoryProperty
    @get:OutputDirectory abstract val jniLibsOutput: DirectoryProperty
    @get:OutputDirectory abstract val assetsOutput: DirectoryProperty
    @get:OutputDirectory abstract val sourceArchiveOutput: DirectoryProperty
}

val buildMedia3Ffmpeg by tasks.registering(BuildMedia3Ffmpeg::class) {
    val script = layout.projectDirectory.file("build_ffmpeg.sh")
    val ndk = androidComponents.sdkComponents.ndkDirectory
    val abis = providers.gradleProperty("target-platform").orElse("android-arm,android-arm64,android-x64").map { targets ->
        targets.split(',').map { target ->
            when (target) {
                "android-arm" -> "armeabi-v7a"
                "android-arm64" -> "arm64-v8a"
                "android-x64" -> "x86_64"
                "android-x86" -> "x86"
                else -> error("Unknown Flutter Android target: $target")
            }
        }.distinct()
    }
    inputs.files(script, layout.projectDirectory.file("../../../tool/fetch_pinned_git.sh"))
    inputs.property("ndkVersion", ffmpegNdkVersion)
    inputs.property("abis", abis)
    javaOutput.set(ffmpegOutput.map { it.dir("java") })
    jniLibsOutput.set(ffmpegOutput.map { it.dir("jniLibs") })
    assetsOutput.set(ffmpegOutput.map { it.dir("assets") })
    sourceArchiveOutput.set(ffmpegOutput.map { it.dir("sources") })
    doFirst {
        commandLine(
            listOf("bash", script.asFile.absolutePath, ndk.get().asFile.absolutePath, ffmpegOutput.get().asFile.absolutePath) +
                abis.get()
        )
    }
}

androidComponents.onVariants { variant ->
    variant.sources.java?.addGeneratedSourceDirectory(buildMedia3Ffmpeg, BuildMedia3Ffmpeg::javaOutput)
    variant.sources.jniLibs?.addGeneratedSourceDirectory(buildMedia3Ffmpeg, BuildMedia3Ffmpeg::jniLibsOutput)
    variant.sources.assets?.addGeneratedSourceDirectory(buildMedia3Ffmpeg, BuildMedia3Ffmpeg::assetsOutput)
}

dependencies {
    val exoplayerVersion = "1.5.0" // OXWALD PATCH: was 1.4.1, matches the FFmpeg decoder
    implementation("androidx.media3:media3-exoplayer:$exoplayerVersion")
    implementation("androidx.media3:media3-exoplayer-dash:$exoplayerVersion")
    implementation("androidx.media3:media3-exoplayer-hls:$exoplayerVersion")
    implementation("androidx.media3:media3-exoplayer-smoothstreaming:$exoplayerVersion")
    compileOnly("org.checkerframework:checker-qual:3.43.0")
    compileOnly("org.jetbrains.kotlin:kotlin-annotations-jvm:1.9.0")
}
