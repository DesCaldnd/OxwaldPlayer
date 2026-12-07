group = "com.oxwald.platform"
version = "1.0-SNAPSHOT"

buildscript {
    val kotlinVersion = "2.4.0"
    repositories {
        google()
        mavenCentral()
    }

    dependencies {
        classpath("com.android.tools.build:gradle:9.1.0")
        classpath("org.jetbrains.kotlin:kotlin-gradle-plugin:$kotlinVersion")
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

android {
    namespace = "com.oxwald.platform"

    compileSdk = 36

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    sourceSets {
        getByName("main") {
            java.srcDirs("src/main/kotlin")
        }
        getByName("test") {
            java.srcDirs("src/test/kotlin")
        }
    }

    defaultConfig {
        minSdk = 26
        // Applied to the app's R8 run (release): JAudioTagger loads frame bodies by reflection.
        consumerProguardFiles("consumer-proguard-rules.pro")
    }

    buildTypes {
        getByName("debug") {
            // `createDebugUnitTestCoverageReport` → JaCoCo report for the pure policy/mapping classes.
            enableUnitTestCoverage = true
        }
    }

    testOptions {
        unitTests {
            isIncludeAndroidResources = true
            all {
                it.outputs.upToDateWhen { false }

                it.testLogging {
                    events("passed", "skipped", "failed", "standardOut", "standardError")
                    showStandardStreams = true
                }
            }
        }
    }
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

dependencies {
    // Tag reading (MP3/FLAC/Ogg/MP4/WMA/WAV/AIFF/DSF); other formats fall back to MediaMetadataRetriever.
    val localJaudiotaggerJar = providers.gradleProperty("oxwaldJaudiotaggerJar").orNull
    if (localJaudiotaggerJar == null) {
        implementation("net.jthink:jaudiotagger:3.0.1")
    } else {
        val jar = file(localJaudiotaggerJar)
        require(jar.isFile) { "oxwaldJaudiotaggerJar must point to a JAR file: $jar" }
        implementation(files(jar))
    }
    testImplementation("junit:junit:4.13.2")
}
