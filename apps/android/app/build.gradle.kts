import java.util.Base64

plugins {
    alias(libs.plugins.android.application)
    alias(libs.plugins.kotlin.compose)
}

android {
    namespace = "com.shubhmangalmatrimony.app"
    compileSdk = 36
    buildToolsVersion = "36.0.0"

    defaultConfig {
        applicationId = "com.shubhmangalmatrimony.app"
        minSdk = 26
        targetSdk = 36
        versionCode = 1
        versionName = "0.1.0"
    }

    buildFeatures {
        compose = true
        buildConfig = true
    }

    buildTypes {
        named("debug") {
            val photoFixture = providers.gradleProperty("isolatedPhotoApp").orNull == "true"
            val realtimeKey = providers.environmentVariable("SHUBHMANGAL_REALTIME_ANON_KEY").orNull.orEmpty()
            if (realtimeKey.isNotEmpty()) {
                require(photoFixture && realtimeKey.matches(Regex("[A-Za-z0-9_-]+\\.[A-Za-z0-9_-]+\\.[A-Za-z0-9_-]+")) && realtimeKey.length <= 768)
                val claims = String(Base64.getUrlDecoder().decode(realtimeKey.split('.')[1]), Charsets.UTF_8)
                require(Regex("\"role\"\\s*:\\s*\"([^\"]+)\"").findAll(claims).singleOrNull()?.groupValues?.get(1) == "anon") {
                    "The isolated Realtime build requires an anonymous fixture key."
                }
            }
            buildConfigField("boolean", "ISOLATED_MEMBER_APP",
                (photoFixture || providers.gradleProperty("isolatedMemberApp").orNull == "true").toString())
            buildConfigField("boolean", "ISOLATED_PHOTO_APP", photoFixture.toString())
            buildConfigField("String", "ISOLATED_REALTIME_ANON_KEY", "\"$realtimeKey\"")
            if (photoFixture) applicationIdSuffix = ".photos"
        }
    }

    androidResources {
        localeFilters += listOf("en", "mr", "kn")
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }
}

kotlin {
    jvmToolchain(17)
}

dependencies {
    implementation(platform(libs.compose.bom))
    implementation(libs.activity.compose)
    implementation(libs.compose.foundation)
    implementation(libs.compose.material3)
    implementation(libs.core.splashscreen)
    implementation(libs.lifecycle.runtime.compose)
    implementation(libs.lifecycle.viewmodel)
    implementation(libs.navigation.compose)
    debugImplementation(libs.okhttp)
    testImplementation(libs.junit)
}
