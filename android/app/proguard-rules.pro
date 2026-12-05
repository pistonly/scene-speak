# ML Kit discovers these registrars by name in the merged manifest.
-keep class com.google.mlkit.** implements com.google.firebase.components.ComponentRegistrar {
    public <init>();
}
