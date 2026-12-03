package com.suipai.scene_speak

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.net.InetSocketAddress
import java.net.Proxy
import java.net.ProxySelector
import java.net.URI

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "scene_speak/platform")
            .setMethodCallHandler { call, result ->
                if (call.method != "modelDownloadProxy") {
                    result.notImplemented()
                } else {
                    result.success((call.arguments as? String)?.let(::proxyFor))
                }
            }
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
