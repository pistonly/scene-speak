package com.suipai.scene_speak

import android.os.Build
import com.google.mlkit.nl.languageid.LanguageIdentification
import com.google.mlkit.nl.languageid.LanguageIdentifier
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.net.InetSocketAddress
import java.net.Proxy
import java.net.ProxySelector
import java.net.URI

class MainActivity : FlutterActivity() {
    private var languageIdentifier: LanguageIdentifier? = null
    private val japaneseCharset = charset("Shift_JIS")

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "scene_speak/platform")
            .setMethodCallHandler { call, result ->
                val text = call.arguments as? String
                when (call.method) {
                    "modelDownloadProxy" -> result.success(text?.let(::proxyFor))
                    "supportsI8mmPhotoInference" -> result.success(
                        Build.VERSION.SDK_INT >= Build.VERSION_CODES.S &&
                            Build.MANUFACTURER.equals("vivo", ignoreCase = true) &&
                            Build.MODEL.equals("V2405A", ignoreCase = true) &&
                            Build.SOC_MODEL.equals("MT6991", ignoreCase = true)
                    )
                    "isJapaneseKanji" -> result.success(
                        text != null && japaneseCharset.newEncoder().canEncode(text)
                    )
                    "identifyStudyLanguage" -> {
                        if (text == null) result.success(null)
                        else identifyStudyLanguage(text, result)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        languageIdentifier?.close()
        languageIdentifier = null
        super.cleanUpFlutterEngine(flutterEngine)
    }

    private fun identifyStudyLanguage(text: String, result: MethodChannel.Result) {
        val identifier = languageIdentifier
            ?: LanguageIdentification.getClient().also { languageIdentifier = it }
        identifier.identifyPossibleLanguages(text)
            .addOnSuccessListener { languages ->
                result.success(languages.associate { it.languageTag to it.confidence.toDouble() })
            }
            .addOnFailureListener { result.error("language_detection", it.message, null) }
    }

    private fun proxyFor(url: String): String? {
        val proxy = runCatching {
            ProxySelector.getDefault()?.select(URI(url))?.firstOrNull()
        }.getOrNull() ?: return null
        if (proxy.type() != Proxy.Type.HTTP) return null
        val address = proxy.address() as? InetSocketAddress ?: return null
        val host = address.hostString
        return "${if (':' in host) "[$host]" else host}:${address.port}"
    }
}
