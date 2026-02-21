package com.kidsgpt.kitten_tts

import android.content.Context
import android.util.Log
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.MethodChannel.MethodCallHandler
import io.flutter.plugin.common.MethodChannel.Result
import java.io.File
import java.io.FileOutputStream
import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.nio.LongBuffer
import java.util.UUID
import ai.onnxruntime.OnnxTensor
import ai.onnxruntime.OrtEnvironment
import ai.onnxruntime.OrtSession

private const val TAG = "KittenTtsPlugin"

/** KittenTtsPlugin */
class KittenTtsPlugin :
    FlutterPlugin,
    MethodCallHandler {
    // The MethodChannel that will the communication between Flutter and native Android
    //
    // This local reference serves to register the plugin with the Flutter Engine and unregister it
    // when the Flutter Engine is detached from the Activity
    private lateinit var channel: MethodChannel

    private var applicationContext: Context? = null
    private var flutterAssets: FlutterPlugin.FlutterAssets? = null
    private var ortEnv: OrtEnvironment? = null
    private var ortSession: OrtSession? = null
    private val voiceCache: MutableMap<String, FloatArray> = mutableMapOf()

    override fun onAttachedToEngine(flutterPluginBinding: FlutterPlugin.FlutterPluginBinding) {
        channel = MethodChannel(flutterPluginBinding.binaryMessenger, "kitten_tts")
        channel.setMethodCallHandler(this)
        applicationContext = flutterPluginBinding.applicationContext
        flutterAssets = flutterPluginBinding.flutterAssets
    }

    override fun onMethodCall(
        call: MethodCall,
        result: Result
    ) {
        try {
            when (call.method) {
                "initialize" -> {
                    val modelAssetPath = call.argument<String>("modelAssetPath")
                        ?: "packages/kitten_tts/assets/model/kitten_tts_nano_v0_8.onnx"
                    initialize(modelAssetPath)
                    result.success(null)
                }
                "synthesizeToFile" -> {
                    val text = call.argument<String>("text") ?: ""
                    val voice = call.argument<String>("voice") ?: "expr-voice-5-m"
                    val language = call.argument<String>("language") ?: "en-US"
                    val speed = call.argument<Double>("speed")?.toFloat() ?: 1.0f
                    val sampleRate = call.argument<Int>("sampleRate") ?: 24000

                    if (!language.lowercase().startsWith("en")) {
                        throw IllegalArgumentException("Only English is supported on-device in GPL-safe mode.")
                    }

                    val outPath = synthesizeToFile(text, voice, speed, sampleRate)
                    result.success(outPath)
                }
                "getVoices" -> {
                    result.success(AVAILABLE_VOICES)
                }
                "getSupportedLanguages" -> {
                    result.success(listOf("en-US"))
                }
                else -> result.notImplemented()
            }
        } catch (t: Throwable) {
            result.error("KITTTEN_TTS_ERROR", t.message, Log.getStackTraceString(t))
        }
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        channel.setMethodCallHandler(null)
        ortSession?.close()
        ortSession = null
        ortEnv?.close()
        ortEnv = null
        voiceCache.clear()
        applicationContext = null
        flutterAssets = null
    }

    private fun initialize(modelAssetPath: String) {
        val ctx = applicationContext ?: throw IllegalStateException("Plugin not attached")

        if (ortEnv == null) {
            ortEnv = OrtEnvironment.getEnvironment()
        }

        if (ortSession != null) return

        val modelFile = extractAssetToFile(ctx, modelAssetPath, "kitten_tts_nano_v0_8.onnx")
        val opts = OrtSession.SessionOptions()
        ortSession = ortEnv!!.createSession(modelFile.absolutePath, opts)
    }

    private fun synthesizeToFile(text: String, voice: String, speed: Float, sampleRate: Int): String {
        val ctx = applicationContext ?: throw IllegalStateException("Plugin not attached")
        val session = ortSession ?: throw IllegalStateException("Call initialize() first")
        val env = ortEnv ?: throw IllegalStateException("ORT env not initialized")

        val cleanText = text.trim()
        if (cleanText.isEmpty()) {
            throw IllegalArgumentException("Text is empty")
        }

        val inputIds = TextEncoder.encode(cleanText)
        val idsBuffer = longArrayToDirectBuffer(inputIds)
        val inputIdsTensor = OnnxTensor.createTensor(env, idsBuffer, longArrayOf(1, inputIds.size.toLong()))

        val style = loadVoiceStyle(ctx, voice, cleanText.length)
        val styleTensor = OnnxTensor.createTensor(env, floatArrayToBuffer(style), longArrayOf(1, 256))

        val speedTensor = OnnxTensor.createTensor(env, floatArrayToBuffer(floatArrayOf(speed)), longArrayOf(1))

        val inputs = mapOf(
            "input_ids" to inputIdsTensor,
            "style" to styleTensor,
            "speed" to speedTensor,
        )

        val output = session.run(inputs)
        val audioAny = output[0].value
        val audio = flattenToFloatArray(audioAny)

        val trimmed = if (audio.size > 5000) audio.copyOfRange(0, audio.size - 5000) else audio
        val outFile = File(ctx.cacheDir, "kitten_tts_${UUID.randomUUID()}.wav")
        writeWavMonoFloat32ToPcm16(outFile, trimmed, sampleRate)

        output.close()
        inputIdsTensor.close()
        styleTensor.close()
        speedTensor.close()

        return outFile.absolutePath
    }

    private fun extractAssetToFile(ctx: Context, assetPath: String, fileName: String): File {
        val assets = flutterAssets ?: throw IllegalStateException("Flutter assets not available")
        val outFile = File(ctx.filesDir, fileName)
        if (outFile.exists() && outFile.length() > 0) return outFile

        val key = assets.getAssetFilePathByName(assetPath)
        ctx.assets.open(key).use { input ->
            FileOutputStream(outFile).use { output ->
                input.copyTo(output)
            }
        }
        return outFile
    }

    private fun loadVoiceStyle(ctx: Context, voice: String, textLen: Int): FloatArray {
        val assets = flutterAssets ?: throw IllegalStateException("Flutter assets not available")
        if (!AVAILABLE_VOICES.contains(voice)) {
            throw IllegalArgumentException("Voice '$voice' not available")
        }

        val all = voiceCache.getOrPut(voice) {
            val assetPath = "packages/kitten_tts/assets/model/voices_bin/$voice.f32"
            val key = assets.getAssetFilePathByName(assetPath)
            ctx.assets.open(key).use { input ->
                val bytes = input.readBytes()
                val fb = ByteBuffer.wrap(bytes).order(ByteOrder.LITTLE_ENDIAN).asFloatBuffer()
                val arr = FloatArray(fb.remaining())
                fb.get(arr)
                arr
            }
        }

        val refId = minOf(textLen, 399)
        val offset = refId * 256
        val out = FloatArray(256)
        System.arraycopy(all, offset, out, 0, 256)
        return out
    }

    private fun floatArrayToBuffer(arr: FloatArray): ByteBuffer {
        val bb = ByteBuffer.allocateDirect(arr.size * 4).order(ByteOrder.nativeOrder())
        for (v in arr) {
            bb.putFloat(v)
        }
        bb.rewind()
        return bb
    }
}

private fun longArrayToDirectBuffer(arr: LongArray): LongBuffer {
    val bb = ByteBuffer.allocateDirect(arr.size * 8).order(ByteOrder.nativeOrder())
    val lb = bb.asLongBuffer()
    lb.put(arr)
    lb.rewind()
    return lb
}

private fun flattenToFloatArray(value: Any?): FloatArray {
    if (value == null) throw IllegalStateException("ORT output is null")
    return when (value) {
        is FloatArray -> value
        is Array<*> -> {
            val first = value.firstOrNull()
            when (first) {
                is FloatArray -> (value as Array<FloatArray>)[0]
                is Array<*> -> flattenToFloatArray(first)
                else -> throw IllegalStateException("Unexpected nested output type: ${first?.javaClass}")
            }
        }
        else -> throw IllegalStateException("Unexpected output type: ${value.javaClass}")
    }
}

private val AVAILABLE_VOICES = listOf(
    "expr-voice-2-m",
    "expr-voice-2-f",
    "expr-voice-3-m",
    "expr-voice-3-f",
    "expr-voice-4-m",
    "expr-voice-4-f",
    "expr-voice-5-m",
    "expr-voice-5-f",
)

private object TextEncoder {
    private val cleaner = TextCleaner()

    fun encode(text: String): LongArray {
        val chunk = ensurePunctuation(text)
        val tokens = basicEnglishTokenize(chunk).joinToString(" ")
        val ids = cleaner.clean(tokens)

        val out = LongArray(ids.size + 2)
        out[0] = 0
        for (i in ids.indices) {
            out[i + 1] = ids[i].toLong()
        }
        out[out.size - 1] = 0
        return out
    }

    private fun basicEnglishTokenize(text: String): List<String> {
        val regex = Regex("\\w+|[^\\w\\s]")
        return regex.findAll(text).map { it.value }.toList()
    }

    private fun ensurePunctuation(text: String): String {
        val t = text.trim()
        if (t.isEmpty()) return t
        val last = t.last()
        return if (last == '.' || last == '!' || last == '?' || last == ',' || last == ';' || last == ':') t else "$t,"
    }
}

private class TextCleaner {
    private val map: Map<Char, Int>

    init {
        val pad = "$"
        val punctuation = ";:,.!?¡¿—…\"«»\"\" "
        val letters = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz"
        val lettersIpa = "ɑɐɒæɓʙβɔɕçɗɖðʤəɘɚɛɜɝɞɟʄɡɠɢʛɦɧħɥʜɨɪʝɭɬɫɮʟɱɯɰŋɳɲɴøɵɸθœɶʘɹɺɾɻʀʁɽʂʃʈʧʉʊʋⱱʌɣɤʍχʎʏʑʐʒʔʡʕʢǀǁǂǃˈˌːˑʼʴʰʱʲʷˠˤ˞↓↑→↗↘'̩'ᵻ"
        val symbols = (pad + punctuation + letters + lettersIpa).toCharArray()
        val m = HashMap<Char, Int>(symbols.size)
        for (i in symbols.indices) {
            m[symbols[i]] = i
        }
        map = m
    }

    fun clean(text: String): IntArray {
        val out = ArrayList<Int>(text.length)
        for (c in text) {
            val v = map[c]
            if (v != null) out.add(v)
        }
        return out.toIntArray()
    }
}

private fun writeWavMonoFloat32ToPcm16(file: File, audio: FloatArray, sampleRate: Int) {
    val numChannels = 1
    val bitsPerSample = 16
    val byteRate = sampleRate * numChannels * (bitsPerSample / 8)
    val blockAlign = numChannels * (bitsPerSample / 8)
    val dataSize = audio.size * 2
    val chunkSize = 36 + dataSize

    FileOutputStream(file).use { out ->
        fun writeString(s: String) {
            out.write(s.toByteArray(Charsets.US_ASCII))
        }
        fun writeLEInt(v: Int) {
            out.write(byteArrayOf(
                (v and 0xFF).toByte(),
                ((v shr 8) and 0xFF).toByte(),
                ((v shr 16) and 0xFF).toByte(),
                ((v shr 24) and 0xFF).toByte(),
            ))
        }
        fun writeLEShort(v: Int) {
            out.write(byteArrayOf(
                (v and 0xFF).toByte(),
                ((v shr 8) and 0xFF).toByte(),
            ))
        }

        writeString("RIFF")
        writeLEInt(chunkSize)
        writeString("WAVE")
        writeString("fmt ")
        writeLEInt(16)
        writeLEShort(1)
        writeLEShort(numChannels)
        writeLEInt(sampleRate)
        writeLEInt(byteRate)
        writeLEShort(blockAlign)
        writeLEShort(bitsPerSample)
        writeString("data")
        writeLEInt(dataSize)

        val bb = ByteBuffer.allocate(audio.size * 2).order(ByteOrder.LITTLE_ENDIAN)
        for (f in audio) {
            val clamped = when {
                f.isNaN() -> 0f
                f < -1f -> -1f
                f > 1f -> 1f
                else -> f
            }
            val s = (clamped * 32767.0f).toInt()
            bb.putShort(s.toShort())
        }
        out.write(bb.array())
    }
}
