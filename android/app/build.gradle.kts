import java.util.Properties
import java.io.FileInputStream

plugins {
    id("com.android.application")
    id("kotlin-android")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

val keystoreProperties = Properties()
val keystorePropertiesFile = rootProject.file("key.properties")
if (keystorePropertiesFile.exists()) {
    FileInputStream(keystorePropertiesFile).use { keystoreProperties.load(it) }
}

val hasReleaseSigning = listOf("keyAlias", "keyPassword", "storeFile", "storePassword")
    .all { !keystoreProperties.getProperty(it).isNullOrBlank() }

android {
    namespace = "vn.shopflow.app"
    compileSdk = flutter.compileSdkVersion
    // Ghim NDK 27 cho khớp yêu cầu của plugin; dòng `ndkVersion = flutter.ndkVersion`
    // trước đây đứng ngay trên và bị dòng này ghi đè, nên đã bỏ cho khỏi gây hiểu nhầm.
    ndkVersion = "27.0.12077973"

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_11
        targetCompatibility = JavaVersion.VERSION_11
    }

    kotlinOptions {
        jvmTarget = JavaVersion.VERSION_11.toString()
    }

    defaultConfig {
        applicationId = "vn.shopflow.app"
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        if (hasReleaseSigning) create("release") {
            keyAlias = keystoreProperties.getProperty("keyAlias")
            keyPassword = keystoreProperties.getProperty("keyPassword")
            storeFile = file(keystoreProperties.getProperty("storeFile"))
            storePassword = keystoreProperties.getProperty("storePassword")
        }
    }

    buildTypes {
        getByName("release") {
            if (hasReleaseSigning) signingConfig = signingConfigs.getByName("release")
            isMinifyEnabled = false
            isShrinkResources = false
        }
    }
}

dependencies {
    // BẮT BUỘC. `res/values*/styles.xml` khai `NormalTheme` kế thừa
    // `Theme.MaterialComponents.DayNight.NoActionBar`. Thư viện chứa theme đó
    // TRƯỚC ĐÂY tới theo đường truyền từ `payhere_mobilesdk_flutter`. Khi bỏ PayHere
    // (cổng Sri Lanka, thay bằng VNPay) thì nó mất theo, và AAPT vỡ với
    //   "resource style/Theme.MaterialComponents.DayNight.NoActionBar not found"
    // ở task :app:processDebugResources. Khai báo tường minh để theme không còn phụ
    // thuộc vào một package thanh toán nào cả.
    implementation("com.google.android.material:material:1.12.0")
}

flutter {
    source = "../.."
}
