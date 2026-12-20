plugins {
    id("com.android.library")
}

val pluginName = "PianoConnectorPlugin"

val pluginPackageName = "org.flop.plugin.android.piano_connector"

android {
    namespace = pluginPackageName
    compileSdk = 36

    buildFeatures {
        buildConfig = true
    }

    defaultConfig {
        minSdk = 24

        manifestPlaceholders["godotPluginName"] = pluginName
        manifestPlaceholders["godotPluginPackageName"] = pluginPackageName
        buildConfigField("String", "GODOT_PLUGIN_NAME", "\"${pluginName}\"")
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }
}

base {
    archivesName.set(pluginName)
}

kotlin {
    compilerOptions {
        jvmTarget.set(org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17)
    }
}

dependencies {
    implementation("org.godotengine:godot:4.8.0.stable")
    implementation("androidx.annotation:annotation-jvm:1.11.0")
    implementation("androidx.activity:activity-ktx:1.13.0")
    // TODO: Additional dependencies should be added to export_plugin.gd as well.
}

// BUILD TASKS DEFINITION
val copyDebugAARToGadotAddons = tasks.register<Copy>("copyDebugAARToGadotAddons") {
    description = "Copies the generated debug AAR binary to the plugin's addons directory"
    from("build/outputs/aar")
    include("$pluginName-debug.aar")
    into("../../godot/addons/$pluginName/bin/debug")
}

val copyReleaseAARToGadotAddons = tasks.register<Copy>("copyReleaseAARToGadotAddons") {
    description = "Copies the generated release AAR binary to the plugin's addons directory"
    from("build/outputs/aar")
    include("$pluginName-release.aar")
    into("../../godot/addons/$pluginName/bin/release")
}

val cleanGadotAddons = tasks.register<Delete>("cleanGadotAddons") {
    delete("../../godot/addons/$pluginName")
}

val copyAddonsToGadot = tasks.register<Copy>("copyAddonsToGadot") {
    description = "Copies the export scripts templates to the plugin's addons directory"

    dependsOn(cleanGadotAddons)
    finalizedBy(copyDebugAARToGadotAddons)
    finalizedBy(copyReleaseAARToGadotAddons)

    from("export_scripts_template")
    into("../../godot/addons/$pluginName")
}

tasks.named("assemble").configure {
    finalizedBy(copyAddonsToGadot)
}

tasks.named<Delete>("clean").configure {
    dependsOn(cleanGadotAddons)
}
