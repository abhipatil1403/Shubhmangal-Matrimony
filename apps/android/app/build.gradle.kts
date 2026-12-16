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
            buildConfigField("boolean", "ISOLATED_MEMBER_APP",
                (photoFixture || providers.gradleProperty("isolatedMemberApp").orNull == "true").toString())
            buildConfigField("boolean", "ISOLATED_PHOTO_APP", photoFixture.toString())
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
    testImplementation(libs.junit)
}
