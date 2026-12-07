group = "com.purpleume.flutter"
version = "0.1.0-beta.0"

buildscript {
    val kotlinVersion = "2.4.20"
    repositories {
        google()
        mavenCentral()
    }

    dependencies {
        classpath("com.android.tools.build:gradle:9.3.1")
        classpath("org.jetbrains.kotlin:kotlin-gradle-plugin:$kotlinVersion")
    }
}

// The purpleUMe Android SDK is published at https://purpleume.com/maven, not on
// Maven Central. Apps add the same repository to their settings.gradle(.kts)
// (see the README): Gradle resolves the app's dependencies with the app's
// repositories.
allprojects {
    repositories {
        google()
        mavenCentral()
        maven("https://purpleume.com/maven")
    }
}

plugins {
    id("com.android.library")
}

android {
    namespace = "com.purpleume.flutter"

    // com.purpleume:rtc is compiled against 36.1, and asks the same of what uses it.
    compileSdk {
        version = release(36) {
            minorApiLevel = 1
        }
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    sourceSets {
        getByName("main") {
            java.srcDirs("src/main/kotlin")
        }
    }

    defaultConfig {
        minSdk = 24
    }
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

dependencies {
    // Keep it the published version: see docs/internal/plans/flutter-sdk.md section 4.
    implementation("com.purpleume:rtc:0.1.0-beta.2")
    implementation("org.jetbrains.kotlinx:kotlinx-coroutines-android:1.9.0")
}
