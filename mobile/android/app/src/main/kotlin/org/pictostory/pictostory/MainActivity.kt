package org.pictostory.pictostory

import android.os.Handler
import android.os.Looper
import com.chaquo.python.Python
import com.chaquo.python.android.AndroidPlatform
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.Executors

/**
 * Relie l'appli Flutter au moteur d'analyse écrit en Python (pictostory.tablette).
 *
 * L'analyse prend plusieurs secondes (chargement de spaCy la première fois) :
 * elle tourne sur un fil à part, et le résultat revient à l'écran ensuite.
 */
class MainActivity : FlutterActivity() {
    private val worker = Executors.newSingleThreadExecutor()
    private val main = Handler(Looper.getMainLooper())

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "pictostory/moteur").setMethodCallHandler { call, result ->
            when (call.method) {
                "analyser" -> {
                    val texte = call.argument<String>("texte") ?: ""
                    val personnages = call.argument<List<String>>("personnages") ?: emptyList()
                    worker.execute {
                        try {
                            if (!Python.isStarted()) Python.start(AndroidPlatform(applicationContext))
                            val module = Python.getInstance().getModule("pictostory.tablette")
                            val json = module.callAttr(
                                "analyser", texte, personnages.toTypedArray(), filesDir.absolutePath
                            ).toString()
                            main.post { result.success(json) }
                        } catch (e: Throwable) {
                            main.post { result.error("analyse", e.message, null) }
                        }
                    }
                }
                else -> result.notImplemented()
            }
        }
    }
}
