plugins {
    id("com.android.application")
    id("org.jetbrains.kotlin.android")
}

// Push needs the Firebase config file. Without it the app still builds and shares
// location, but push notifications stay off.
val hasFirebaseConfig = file("google-services.json").exists()
if (hasFirebaseConfig) {
    apply(plugin = "com.google.gms.google-services")
}

// Server address shown on the sign-in screen. Set it with -PserverUrl=https://... or the
// FAST_EPOST_SERVER_URL environment variable; the messenger can still change it there.
val serverUrl: String = (findProperty("serverUrl") as String?)
    ?: System.getenv("FAST_EPOST_SERVER_URL")
    ?: ""

// Release signing comes from environment variables so the keystore never enters the repo.
val keystorePath: String? = System.getenv("ANDROID_KEYSTORE_PATH")

android {
    namespace = "com.fastepost.messenger"
    compileSdk = 35

    defaultConfig {
        applicationId = "com.fastepost.messenger"
        minSdk = 26
        targetSdk = 35
        versionCode = (System.getenv("GITHUB_RUN_NUMBER") ?: "1").toInt()
        versionName = "1.0.${System.getenv("GITHUB_RUN_NUMBER") ?: "0"}"

        buildConfigField("String", "DEFAULT_SERVER_URL", "\"${serverUrl.replace("\"", "")}\"")
        buildConfigField("boolean", "PUSH_ENABLED", hasFirebaseConfig.toString())
    }

    signingConfigs {
        if (keystorePath != null) {
            create("release") {
                storeFile = file(keystorePath)
                storePassword = System.getenv("ANDROID_KEYSTORE_PASSWORD")
                keyAlias = System.getenv("ANDROID_KEY_ALIAS")
                keyPassword = System.getenv("ANDROID_KEY_PASSWORD")
            }
        }
    }

    buildTypes {
        release {
            isMinifyEnabled = false
            if (keystorePath != null) {
                signingConfig = signingConfigs.getByName("release")
            }
        }
    }

    buildFeatures {
        buildConfig = true
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    kotlinOptions {
        jvmTarget = "17"
    }
}

dependencies {
    implementation("androidx.core:core-ktx:1.15.0")
    implementation("androidx.appcompat:appcompat:1.7.0")
    implementation("androidx.lifecycle:lifecycle-runtime-ktx:2.8.7")
    implementation("org.jetbrains.kotlinx:kotlinx-coroutines-android:1.9.0")
    implementation("com.google.android.gms:play-services-location:21.3.0")
    implementation(platform("com.google.firebase:firebase-bom:33.7.0"))
    implementation("com.google.firebase:firebase-messaging")
}
