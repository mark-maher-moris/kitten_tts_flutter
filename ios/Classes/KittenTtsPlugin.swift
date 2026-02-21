import Flutter
import UIKit
import onnxruntime_objc

private let availableVoices: [String] = [
  "expr-voice-2-m",
  "expr-voice-2-f",
  "expr-voice-3-m",
  "expr-voice-3-f",
  "expr-voice-4-m",
  "expr-voice-4-f",
  "expr-voice-5-m",
  "expr-voice-5-f",
]

public class KittenTtsPlugin: NSObject, FlutterPlugin {
  private var registrar: FlutterPluginRegistrar?
  private var env: ORTEnv?
  private var session: ORTSession?
  private var voiceCache: [String: [Float]] = [:]
  private var voicesAssetDir: String = "assets/model/voices_bin"

  public static func register(with registrar: FlutterPluginRegistrar) {
    let channel = FlutterMethodChannel(name: "kitten_tts", binaryMessenger: registrar.messenger())
    let instance = KittenTtsPlugin()
    instance.registrar = registrar
    registrar.addMethodCallDelegate(instance, channel: channel)
  }

  public func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "initialize":
      let args = call.arguments as? [String: Any]
      let modelAssetPath = (args?["modelAssetPath"] as? String) ?? "packages/kitten_tts/assets/model/kitten_tts_nano_v0_8.onnx"
      let voicesAssetDir = (args?["voicesAssetDir"] as? String) ?? "packages/kitten_tts/assets/model/voices_bin"
      do {
        try initialize(modelAssetPath: modelAssetPath, voicesAssetDir: voicesAssetDir)
        result(nil)
      } catch {
        result(FlutterError(code: "KITTTEN_TTS_ERROR", message: error.localizedDescription, details: nil))
      }
    case "synthesizeToFile":
      let args = call.arguments as? [String: Any]
      let text = (args?["text"] as? String) ?? ""
      let voice = (args?["voice"] as? String) ?? "expr-voice-5-m"
      let language = (args?["language"] as? String) ?? "en-US"
      let speed = (args?["speed"] as? Double) ?? 1.0
      let sampleRate = (args?["sampleRate"] as? Int) ?? 24000

      if !language.lowercased().hasPrefix("en") {
        result(FlutterError(code: "KITTTEN_TTS_UNSUPPORTED_LANG", message: "Only English is supported on-device in GPL-safe mode.", details: nil))
        return
      }

      do {
        let path = try synthesizeToFile(text: text, voice: voice, speed: Float(speed), sampleRate: sampleRate)
        result(path)
      } catch {
        result(FlutterError(code: "KITTTEN_TTS_ERROR", message: error.localizedDescription, details: nil))
      }
    case "getVoices":
      result(availableVoices)
    case "getSupportedLanguages":
      result(["en-US"])
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  private func initialize(modelAssetPath: String, voicesAssetDir: String) throws {
    self.voicesAssetDir = voicesAssetDir
    if env == nil {
      env = try ORTEnv(loggingLevel: ORTLoggingLevel.warning)
    }
    if session != nil { return }

    guard let modelPath = try flutterAssetToFilePath(assetPath: modelAssetPath, fileName: "kitten_tts_nano_v0_8.onnx") else {
      throw NSError(domain: "kitten_tts", code: 1, userInfo: [NSLocalizedDescriptionKey: "Unable to load model asset"])
    }

    session = try ORTSession(env: env!, modelPath: modelPath, sessionOptions: nil)
  }

  private func synthesizeToFile(text: String, voice: String, speed: Float, sampleRate: Int) throws -> String {
    guard let session = session, let env = env else {
      throw NSError(domain: "kitten_tts", code: 2, userInfo: [NSLocalizedDescriptionKey: "Call initialize() first"])
    }
    let cleanText = text.trimmingCharacters(in: .whitespacesAndNewlines)
    if cleanText.isEmpty {
      throw NSError(domain: "kitten_tts", code: 3, userInfo: [NSLocalizedDescriptionKey: "Text is empty"])
    }
    if !availableVoices.contains(voice) {
      throw NSError(domain: "kitten_tts", code: 4, userInfo: [NSLocalizedDescriptionKey: "Voice not available"])
    }

    let inputIds = TextEncoder.encode(text: cleanText)
    let inputIdsData = dataCopiedFromArray(inputIds)
    let inputIdsValue = try ORTValue(
      tensorData: NSMutableData(data: inputIdsData),
      elementType: ORTTensorElementDataType.int64,
      shape: [1, NSNumber(value: inputIds.count)])

    let style = try loadVoiceStyle(voice: voice, textLen: cleanText.count)
    let styleData = dataCopiedFromArray(style)
    let styleValue = try ORTValue(
      tensorData: NSMutableData(data: styleData),
      elementType: ORTTensorElementDataType.float,
      shape: [1, 256])

    let speedValue = try ORTValue(
      tensorData: NSMutableData(data: dataCopiedFromArray([speed])),
      elementType: ORTTensorElementDataType.float,
      shape: [1])

    let outNames = try session.outputNames()
    guard let firstOut = outNames.first else {
      throw NSError(domain: "kitten_tts", code: 5, userInfo: [NSLocalizedDescriptionKey: "Model has no outputs"])
    }

    let outputs = try session.run(
      withInputs: ["input_ids": inputIdsValue, "style": styleValue, "speed": speedValue],
      outputNames: [firstOut],
      runOptions: nil)

    guard let outValue = outputs[firstOut] else {
      throw NSError(domain: "kitten_tts", code: 6, userInfo: [NSLocalizedDescriptionKey: "Missing output"])
    }

    let audioData = try outValue.tensorData() as Data
    guard var audio: [Float32] = arrayCopiedFromData(audioData) else {
      throw NSError(domain: "kitten_tts", code: 7, userInfo: [NSLocalizedDescriptionKey: "Failed to decode audio output"])
    }

    if audio.count > 5000 {
      audio.removeLast(5000)
    }

    let fileName = "kitten_tts_\(UUID().uuidString).wav"
    let outUrl = FileManager.default.temporaryDirectory.appendingPathComponent(fileName)
    try writeWavMonoFloat32ToPcm16(url: outUrl, audio: audio, sampleRate: sampleRate)
    return outUrl.path
  }

  private func flutterAssetToFilePath(assetPath: String, fileName: String) throws -> String? {
    guard let registrar = registrar else { return nil }
    let key = registrar.lookupKey(forAsset: assetPath)
    guard let assetUrl = Bundle.main.url(forResource: key, withExtension: nil) else {
      return nil
    }
    let outUrl = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!.appendingPathComponent(fileName)
    if FileManager.default.fileExists(atPath: outUrl.path) {
      return outUrl.path
    }
    let data = try Data(contentsOf: assetUrl)
    try data.write(to: outUrl)
    return outUrl.path
  }

  private func loadVoiceStyle(voice: String, textLen: Int) throws -> [Float] {
    if let cached = voiceCache[voice] {
      return sliceStyle(all: cached, textLen: textLen)
    }

    guard let registrar = registrar else {
      throw NSError(domain: "kitten_tts", code: 10, userInfo: [NSLocalizedDescriptionKey: "Registrar not available"])
    }
    let assetPath = "\(voicesAssetDir)/\(voice).f32"
    let key = registrar.lookupKey(forAsset: assetPath)
    guard let assetUrl = Bundle.main.url(forResource: key, withExtension: nil) else {
      throw NSError(domain: "kitten_tts", code: 11, userInfo: [NSLocalizedDescriptionKey: "Unable to load voice asset"])
    }
    let data = try Data(contentsOf: assetUrl)
    let floats: [Float32] = data.withUnsafeBytes { rawPtr in
      let ptr = rawPtr.bindMemory(to: Float32.self)
      return Array(ptr)
    }
    let all = floats.map { Float($0) }
    voiceCache[voice] = all
    return sliceStyle(all: all, textLen: textLen)
  }

  private func sliceStyle(all: [Float], textLen: Int) -> [Float] {
    let refId = min(textLen, 399)
    let offset = refId * 256
    if all.count < offset + 256 {
      return Array(repeating: 0.0, count: 256)
    }
    return Array(all[offset..<(offset + 256)])
  }
}

private func dataCopiedFromArray<T>(_ array: [T]) -> Data {
  return array.withUnsafeBufferPointer { buffer -> Data in
    return Data(buffer: buffer)
  }
}

private func arrayCopiedFromData<T>(_ data: Data) -> [T]? {
  guard data.count % MemoryLayout<T>.stride == 0 else { return nil }
  return data.withUnsafeBytes { bytes -> [T] in
    return Array(bytes.bindMemory(to: T.self))
  }
}

private func writeWavMonoFloat32ToPcm16(url: URL, audio: [Float32], sampleRate: Int) throws {
  let numChannels: UInt16 = 1
  let bitsPerSample: UInt16 = 16
  let byteRate: UInt32 = UInt32(sampleRate) * UInt32(numChannels) * UInt32(bitsPerSample / 8)
  let blockAlign: UInt16 = numChannels * (bitsPerSample / 8)
  let dataSize: UInt32 = UInt32(audio.count * 2)
  let chunkSize: UInt32 = 36 + dataSize

  var data = Data()
  data.append("RIFF".data(using: .ascii)!)
  data.append(contentsOf: chunkSize.littleEndianBytes)
  data.append("WAVE".data(using: .ascii)!)
  data.append("fmt ".data(using: .ascii)!)
  data.append(contentsOf: UInt32(16).littleEndianBytes)
  data.append(contentsOf: UInt16(1).littleEndianBytes)
  data.append(contentsOf: numChannels.littleEndianBytes)
  data.append(contentsOf: UInt32(sampleRate).littleEndianBytes)
  data.append(contentsOf: byteRate.littleEndianBytes)
  data.append(contentsOf: blockAlign.littleEndianBytes)
  data.append(contentsOf: bitsPerSample.littleEndianBytes)
  data.append("data".data(using: .ascii)!)
  data.append(contentsOf: dataSize.littleEndianBytes)

  for f in audio {
    let clamped: Float32
    if f.isNaN { clamped = 0 }
    else if f < -1 { clamped = -1 }
    else if f > 1 { clamped = 1 }
    else { clamped = f }
    let s = Int16(clamped * 32767)
    data.append(contentsOf: UInt16(bitPattern: s).littleEndianBytes)
  }

  try data.write(to: url)
}

private extension FixedWidthInteger {
  var littleEndianBytes: [UInt8] {
    var le = self.littleEndian
    return withUnsafeBytes(of: &le) { Array($0) }
  }
}

private enum TextEncoder {
  private static let cleaner = TextCleaner()

  static func encode(text: String) -> [Int64] {
    let chunk = ensurePunctuation(text)
    let tokens = basicEnglishTokenize(chunk).joined(separator: " ")
    let ids = cleaner.clean(text: tokens)

    var out: [Int64] = [0]
    out.append(contentsOf: ids.map { Int64($0) })
    out.append(0)
    return out
  }

  private static func basicEnglishTokenize(_ text: String) -> [String] {
    let pattern = "\\w+|[^\\w\\s]"
    let regex = try! NSRegularExpression(pattern: pattern, options: [])
    let ns = text as NSString
    let matches = regex.matches(in: text, options: [], range: NSRange(location: 0, length: ns.length))
    return matches.map { ns.substring(with: $0.range) }
  }

  private static func ensurePunctuation(_ text: String) -> String {
    let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
    guard let last = t.last else { return t }
    if ".!?,;:".contains(last) { return t }
    return t + ","
  }
}

private final class TextCleaner {
  private let dict: [Character: Int]

  init() {
    let pad = "$"
    let punctuation = ";:,.!?¡¿—…\"«»\"\" "
    let letters = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz"
    let lettersIpa = "ɑɐɒæɓʙβɔɕçɗɖðʤəɘɚɛɜɝɞɟʄɡɠɢʛɦɧħɥʜɨɪʝɭɬɫɮʟɱɯɰŋɳɲɴøɵɸθœɶʘɹɺɾɻʀʁɽʂʃʈʧʉʊʋⱱʌɣɤʍχʎʏʑʐʒʔʡʕʢǀǁǂǃˈˌːˑʼʴʰʱʲʷˠˤ˞↓↑→↗↘'̩'ᵻ"
    let symbols = Array((pad + punctuation + letters + lettersIpa))
    var m: [Character: Int] = [:]
    for (i, c) in symbols.enumerated() {
      m[c] = i
    }
    dict = m
  }

  func clean(text: String) -> [Int] {
    var out: [Int] = []
    out.reserveCapacity(text.count)
    for c in text {
      if let v = dict[c] { out.append(v) }
    }
    return out
  }
}
