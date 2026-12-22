plugins {
    id("com.android.application")
    id("org.jetbrains.kotlin.android")
}

android {
    namespace = "com.diagnostics.batteryprobe"
    compileSdk = 35

    defaultConfig {
        applicationId = "com.diagnostics.batteryprobe"
        minSdk = 21
        targetSdk = 35
        versionCode = 1
        versionName = "1.0.0"
    }

    // Подпись debug-варианта выполняется автоматически (debug keystore),
    // signingConfig не задаётся намеренно.
    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_11
        targetCompatibility = JavaVersion.VERSION_11
    }
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_11
    }
}
