group = "com.purpleume.flutter"
version = "0.1.0-beta.2"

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
// repositories. The repository serves com.purpleume only, and com.purpleume
// comes only from it.
allprojects {
    repositories {
        google()
        mavenCentral()
        exclusiveContent {
            forRepository { maven("https://purpleume.com/maven") }
            filter { includeGroup("com.purpleume") }
        }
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
    // Keep it the published version of the native SDK.
    implementation("com.purpleume:rtc:0.1.0-beta.3")
    implementation("org.jetbrains.kotlinx:kotlinx-coroutines-android:1.9.0")
}
