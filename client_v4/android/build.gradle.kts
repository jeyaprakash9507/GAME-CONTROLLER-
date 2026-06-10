allprojects {
    repositories {
        google()
        mavenCentral()
    }
}

val newBuildDir: Directory =
    rootProject.layout.buildDirectory
        .dir("../../build")
        .get()
rootProject.layout.buildDirectory.value(newBuildDir)

subprojects {
    val newSubprojectBuildDir: Directory = newBuildDir.dir(project.name)
    project.layout.buildDirectory.value(newSubprojectBuildDir)
}
subprojects {
    project.evaluationDependsOn(":app")
}

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}

subprojects {
    val subproject = this
    if (subproject.state.executed) {
        val androidExt = subproject.extensions.findByName("android")
        if (androidExt != null) {
            val android = androidExt as com.android.build.gradle.BaseExtension
            android.compileSdkVersion(36)
        }
    } else {
        subproject.afterEvaluate {
            val androidExt = subproject.extensions.findByName("android")
            if (androidExt != null) {
                val android = androidExt as com.android.build.gradle.BaseExtension
                android.compileSdkVersion(36)
            }
        }
    }
}
