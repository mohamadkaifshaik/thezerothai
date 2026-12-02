import AVFoundation
import Flutter
import UIKit

/// Native iOS video transcoder backed by AVFoundation.
///
/// Channel `dzeroth/video_transcoder`:
/// - `transcode`: H.264/AAC MP4 with trim, mute, max-1920 scale, 30fps cap, and timed PNG overlays.
/// - `probe`: Display width/height (preferredTransform-aware) and durationSeconds.
/// - `extractPoster`: Scaled JPEG frame at a requested timestamp.
/// - `extractCaptionAudio`: Mono 16 kHz Ogg Opus segment for backend speech transcription.
/// - `cancel`: Best-effort cancellation of an in-flight export job by `jobId`.
final class VideoTranscoderChannel: NSObject {
  static let channelName = "dzeroth/video_transcoder"

  private let channel: FlutterMethodChannel
  private let queue = DispatchQueue(label: "com.dzeroth.video_transcoder", qos: .userInitiated)
  private let lock = NSLock()
  private var activeExports: [String: AVAssetExportSession] = [:]

  init(messenger: FlutterBinaryMessenger) {
    self.channel = FlutterMethodChannel(name: Self.channelName, binaryMessenger: messenger)
    super.init()
    self.channel.setMethodCallHandler { [weak self] call, result in
      self?.handle(call, result: result)
    }
  }

  private func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "transcode":
      handleTranscode(call, result: result)
    case "probe":
      queue.async { self.handleProbe(call, result: result) }
    case "extractPoster":
      queue.async { self.handleExtractPoster(call, result: result) }
    case "extractCaptionAudio":
      queue.async { self.handleExtractCaptionAudio(call, result: result) }
    case "cancel":
      handleCancel(call, result: result)
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  private func handleCancel(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    if let args = call.arguments as? [String: Any], let jobId = args["jobId"] as? String {
      lock.lock()
      let session = activeExports.removeValue(forKey: jobId)
      lock.unlock()
      session?.cancelExport()
    }
    result(nil)
  }

  private func handleTranscode(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    guard let args = call.arguments as? [String: Any],
          let jobId = args["jobId"] as? String,
          let inputPath = args["inputPath"] as? String,
          let outputPath = args["outputPath"] as? String else {
      result(FlutterError(code: "invalid_args", message: "Missing transcode arguments.", details: nil))
      return
    }
    let startMs = (args["startMs"] as? NSNumber)?.int64Value ?? 0
    let lengthMs = (args["lengthMs"] as? NSNumber)?.int64Value ?? 301_000
    let muted = (args["muted"] as? Bool) ?? false
    let maxDimension = CGFloat((args["maxDimension"] as? NSNumber)?.doubleValue ?? 1920.0)
    let maxFps = Int32((args["maxFps"] as? NSNumber)?.intValue ?? 30)
    let rawOverlays = (args["overlays"] as? [[String: Any]]) ?? []

    queue.async {
      let inputURL = URL(fileURLWithPath: inputPath)
      let outputURL = URL(fileURLWithPath: outputPath)
      try? FileManager.default.removeItem(at: outputURL)

      let asset = AVURLAsset(url: inputURL)
      guard let videoTrack = asset.tracks(withMediaType: .video).first else {
        self.replyError(result, code: "transcode_failed", message: "No video track found.")
        return
      }

      let composition = AVMutableComposition()
      let assetDuration = asset.duration
      let clipStart = CMTime(value: max(0, startMs), timescale: 1000)
      let requestedEnd = CMTime(value: max(0, startMs) + max(1, lengthMs), timescale: 1000)
      let clipEnd = min(requestedEnd, assetDuration)
      let timeRange = CMTimeRange(start: clipStart, end: clipEnd)
      guard timeRange.duration.seconds > 0 else {
        self.replyError(result, code: "transcode_failed", message: "Invalid trim range.")
        return
      }

      do {
        guard let compVideo = composition.addMutableTrack(
          withMediaType: .video,
          preferredTrackID: kCMPersistentTrackID_Invalid
        ) else {
          self.replyError(result, code: "transcode_failed", message: "Could not create video track.")
          return
        }
        try compVideo.insertTimeRange(timeRange, of: videoTrack, at: .zero)
        compVideo.preferredTransform = videoTrack.preferredTransform

        if !muted, let audioTrack = asset.tracks(withMediaType: .audio).first,
           let compAudio = composition.addMutableTrack(
             withMediaType: .audio,
             preferredTrackID: kCMPersistentTrackID_Invalid
           ) {
          try compAudio.insertTimeRange(timeRange, of: audioTrack, at: .zero)
        }

        let transformed = videoTrack.naturalSize.applying(videoTrack.preferredTransform)
        let naturalW = abs(transformed.width)
        let naturalH = abs(transformed.height)
        let scale = min(1.0, min(maxDimension / max(1, naturalW), maxDimension / max(1, naturalH)))
        let renderW = max(2, Int(floor((naturalW * scale) / 2.0)) * 2)
        let renderH = max(2, Int(floor((naturalH * scale) / 2.0)) * 2)
        let renderSize = CGSize(width: renderW, height: renderH)

        let videoComp = AVMutableVideoComposition()
        videoComp.renderSize = renderSize
        videoComp.frameDuration = CMTime(value: 1, timescale: maxFps)

        let instruction = AVMutableVideoCompositionInstruction()
        instruction.timeRange = CMTimeRange(start: .zero, duration: timeRange.duration)
        let layerInstruction = AVMutableVideoCompositionLayerInstruction(assetTrack: compVideo)

        var transform = videoTrack.preferredTransform
        let bounds = CGRect(origin: .zero, size: videoTrack.naturalSize).applying(transform)
        transform = transform.concatenating(CGAffineTransform(translationX: -bounds.origin.x, y: -bounds.origin.y))
        transform = transform.concatenating(CGAffineTransform(scaleX: CGFloat(renderW) / max(1, naturalW), y: CGFloat(renderH) / max(1, naturalH)))
        layerInstruction.setTransform(transform, at: .zero)
        instruction.layerInstructions = [layerInstruction]
        videoComp.instructions = [instruction]

        if !rawOverlays.isEmpty {
          let parentLayer = CALayer()
          let videoLayer = CALayer()
          parentLayer.frame = CGRect(origin: .zero, size: renderSize)
          videoLayer.frame = CGRect(origin: .zero, size: renderSize)
          parentLayer.addSublayer(videoLayer)

          for overlay in rawOverlays {
            guard let path = overlay["path"] as? String,
                  let image = UIImage(contentsOfFile: path),
                  let cgImage = image.cgImage else { continue }
            let pos = (overlay["position"] as? String) ?? "center"
            let w = min(renderSize.width, CGFloat(cgImage.width))
            let h = min(renderSize.height, CGFloat(cgImage.height))
            let x = (renderSize.width - w) / 2.0
            let y: CGFloat
            switch pos {
            case "top":
              y = renderSize.height - h - renderSize.height * 0.07
            case "bottom":
              y = renderSize.height * 0.07
            default:
              y = (renderSize.height - h) / 2.0
            }
            let imgLayer = CALayer()
            imgLayer.contents = cgImage
            imgLayer.frame = CGRect(x: x, y: y, width: w, height: h)
            if let startOverlayMs = (overlay["startMs"] as? NSNumber)?.doubleValue,
               let endOverlayMs = (overlay["endMs"] as? NSNumber)?.doubleValue {
              let startSec = max(0, startOverlayMs / 1000.0)
              let endSec = max(startSec, endOverlayMs / 1000.0)
              imgLayer.opacity = 0
              let show = CABasicAnimation(keyPath: "opacity")
              show.fromValue = 1
              show.toValue = 1
              show.beginTime = AVCoreAnimationBeginTimeAtZero + startSec
              show.duration = max(0.01, endSec - startSec)
              show.fillMode = .both
              show.isRemovedOnCompletion = false
              imgLayer.add(show, forKey: "visibility")
            }
            parentLayer.addSublayer(imgLayer)
          }
          videoComp.animationTool = AVVideoCompositionCoreAnimationTool(
            postProcessingAsVideoLayer: videoLayer,
            in: parentLayer
          )
        }

        guard let exportSession = AVAssetExportSession(
          asset: composition,
          presetName: AVAssetExportPresetHighestQuality
        ) else {
          self.replyError(result, code: "transcode_failed", message: "Could not initialize export session.")
          return
        }
        exportSession.outputURL = outputURL
        exportSession.outputFileType = .mp4
        exportSession.shouldOptimizeForNetworkUse = true
        exportSession.videoComposition = videoComp

        self.lock.lock()
        self.activeExports[jobId] = exportSession
        self.lock.unlock()

        exportSession.exportAsynchronously {
          self.lock.lock()
          self.activeExports.removeValue(forKey: jobId)
          self.lock.unlock()
          switch exportSession.status {
          case .completed:
            self.replySuccess(result, nil)
          default:
            self.replyError(
              result,
              code: "transcode_failed",
              message: exportSession.error?.localizedDescription ?? "Could not transcode video."
            )
          }
        }
      } catch {
        self.replyError(result, code: "transcode_failed", message: error.localizedDescription)
      }
    }
  }

  private func handleProbe(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    guard let args = call.arguments as? [String: Any],
          let path = args["path"] as? String else {
      replyError(result, code: "invalid_args", message: "Missing path.")
      return
    }
    let asset = AVURLAsset(url: URL(fileURLWithPath: path))
    guard let track = asset.tracks(withMediaType: .video).first else {
      replyError(result, code: "probe_failed", message: "No video track.")
      return
    }
    let size = track.naturalSize.applying(track.preferredTransform)
    replySuccess(result, [
      "width": Int(abs(size.width).rounded()),
      "height": Int(abs(size.height).rounded()),
      "durationSeconds": asset.duration.seconds,
    ])
  }

  private func handleExtractPoster(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    guard let args = call.arguments as? [String: Any],
          let inputPath = args["inputPath"] as? String,
          let outputPath = args["outputPath"] as? String else {
      replyError(result, code: "invalid_args", message: "Missing poster arguments.")
      return
    }
    let atMs = (args["atMs"] as? NSNumber)?.int64Value ?? 0
    let maxWidth = CGFloat((args["maxWidth"] as? NSNumber)?.doubleValue ?? 480.0)

    let asset = AVURLAsset(url: URL(fileURLWithPath: inputPath))
    let generator = AVAssetImageGenerator(asset: asset)
    generator.appliesPreferredTrackTransform = true
    generator.maximumSize = CGSize(width: maxWidth, height: maxWidth)
    let time = CMTime(value: max(0, atMs), timescale: 1000)
    do {
      let cgImage = try generator.copyCGImage(at: time, actualTime: nil)
      let image = UIImage(cgImage: cgImage)
      guard let jpeg = image.jpegData(compressionQuality: 0.85) else {
        replySuccess(result, false)
        return
      }
      try jpeg.write(to: URL(fileURLWithPath: outputPath))
      replySuccess(result, true)
    } catch {
      replySuccess(result, false)
    }
  }

  private func handleExtractCaptionAudio(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    guard let args = call.arguments as? [String: Any],
          let inputPath = args["inputPath"] as? String,
          let outputPath = args["outputPath"] as? String else {
      replyError(result, code: "invalid_args", message: "Missing caption audio arguments.")
      return
    }
    let startMs = (args["startMs"] as? NSNumber)?.int64Value ?? 0
    let lengthMs = (args["lengthMs"] as? NSNumber)?.int64Value ?? 0
    do {
      try extractMonoOpusOgg(
        inputURL: URL(fileURLWithPath: inputPath),
        outputURL: URL(fileURLWithPath: outputPath),
        startSec: Double(max(0, startMs)) / 1000.0,
        lengthSec: Double(max(1, lengthMs)) / 1000.0
      )
      replySuccess(result, nil)
    } catch {
      try? FileManager.default.removeItem(at: URL(fileURLWithPath: outputPath))
      replyError(result, code: "audio_extract_failed", message: error.localizedDescription)
    }
  }

  private func extractMonoOpusOgg(
    inputURL: URL,
    outputURL: URL,
    startSec: Double,
    lengthSec: Double
  ) throws {
    let asset = AVURLAsset(url: inputURL)
    guard let audioTrack = asset.tracks(withMediaType: .audio).first else {
      throw NSError(domain: "VideoTranscoder", code: 1, userInfo: [NSLocalizedDescriptionKey: "No audio track"])
    }
    let reader = try AVAssetReader(asset: asset)
    reader.timeRange = CMTimeRange(
      start: CMTime(seconds: startSec, preferredTimescale: 48_000),
      duration: CMTime(seconds: lengthSec, preferredTimescale: 48_000)
    )
    let pcmSettings: [String: Any] = [
      AVFormatIDKey: kAudioFormatLinearPCM,
      AVSampleRateKey: 16_000,
      AVNumberOfChannelsKey: 1,
      AVLinearPCMBitDepthKey: 16,
      AVLinearPCMIsFloatKey: false,
      AVLinearPCMIsBigEndianKey: false,
      AVLinearPCMIsNonInterleaved: false,
    ]
    let output = AVAssetReaderTrackOutput(track: audioTrack, outputSettings: pcmSettings)
    reader.add(output)
    guard reader.startReading() else {
      throw reader.error ?? NSError(domain: "VideoTranscoder", code: 2, userInfo: nil)
    }
    var pcmData = Data()
    while let sampleBuffer = output.copyNextSampleBuffer(),
          let block = CMSampleBufferGetDataBuffer(sampleBuffer) {
      let length = CMBlockBufferGetDataLength(block)
      var chunk = Data(count: length)
      chunk.withUnsafeMutableBytes { ptr in
        if let base = ptr.baseAddress {
          CMBlockBufferCopyDataBytes(block, atOffset: 0, dataLength: length, destination: base)
        }
      }
      pcmData.append(chunk)
    }
    guard !pcmData.isEmpty else {
      throw NSError(domain: "VideoTranscoder", code: 3, userInfo: [NSLocalizedDescriptionKey: "Empty audio"])
    }

    guard let inputFormat = AVAudioFormat(
      commonFormat: .pcmFormatInt16,
      sampleRate: 16_000,
      channels: 1,
      interleaved: true
    ) else {
      throw NSError(domain: "VideoTranscoder", code: 4, userInfo: nil)
    }
    var opusDesc = AudioStreamBasicDescription(
      mSampleRate: 16_000,
      mFormatID: kAudioFormatOpus,
      mFormatFlags: 0,
      mBytesPerPacket: 0,
      mFramesPerPacket: 320,
      mBytesPerFrame: 0,
      mChannelsPerFrame: 1,
      mBitsPerChannel: 0,
      mReserved: 0
    )
    guard let opusFormat = AVAudioFormat(streamDescription: &opusDesc),
          let converter = AVAudioConverter(from: inputFormat, to: opusFormat) else {
      throw NSError(domain: "VideoTranscoder", code: 5, userInfo: [NSLocalizedDescriptionKey: "Opus encoder unavailable"])
    }
    converter.bitRate = 20_000

    let totalFrames = pcmData.count / 2
    guard let srcBuffer = AVAudioPCMBuffer(pcmFormat: inputFormat, frameCapacity: AVAudioFrameCount(totalFrames)) else {
      throw NSError(domain: "VideoTranscoder", code: 6, userInfo: nil)
    }
    srcBuffer.frameLength = AVAudioFrameCount(totalFrames)
    pcmData.withUnsafeBytes { raw in
      if let src = raw.baseAddress, let dst = srcBuffer.int16ChannelData?[0] {
        memcpy(dst, src, pcmData.count)
      }
    }

    var packets: [Data] = []
    var consumed = false
    let packetCapacity: AVAudioPacketCount = 64
    while true {
      let compressed = AVAudioCompressedBuffer(
        format: opusFormat,
        packetCapacity: packetCapacity,
        maximumPacketSize: 1275
      )
      var convError: NSError?
      let status = converter.convert(to: compressed, error: &convError) { _, outStatus in
        if consumed {
          outStatus.pointee = .endOfStream
          return nil
        }
        consumed = true
        outStatus.pointee = .haveData
        return srcBuffer
      }
      if status == .error, let err = convError { throw err }
      if compressed.packetCount > 0, let descs = compressed.packetDescriptions {
        for i in 0..<Int(compressed.packetCount) {
          let desc = descs[i]
          let pkt = Data(
            bytes: compressed.data.advanced(by: Int(desc.mStartOffset)),
            count: Int(desc.mDataByteSize)
          )
          packets.append(pkt)
        }
      }
      if status == .endOfStream || compressed.packetCount == 0 { break }
    }
    let oggData = OggOpusMuxer.mux(packets: packets, sampleRate: 16_000, channels: 1)
    try oggData.write(to: outputURL)
  }

  private func replySuccess(_ result: @escaping FlutterResult, _ value: Any?) {
    DispatchQueue.main.async { result(value) }
  }

  private func replyError(_ result: @escaping FlutterResult, code: String, message: String) {
    DispatchQueue.main.async {
      result(FlutterError(code: code, message: message, details: nil))
    }
  }
}

/// Minimal Ogg Opus muxer producing RFC 7845 compliant `OggS` + `OpusHead` + `OpusTags` streams.
private enum OggOpusMuxer {
  static func mux(packets: [Data], sampleRate: UInt32, channels: UInt8) -> Data {
    let serial: UInt32 = 0x445A4F50 // "DZOP"
    var out = Data()
    var seq: UInt32 = 0

    // OpusHead (19 bytes)
    var head = Data("OpusHead".utf8)
    head.append(1) // version
    head.append(channels)
    appendLE16(&head, 312) // pre-skip (48 kHz samples)
    appendLE32(&head, sampleRate)
    appendLE16(&head, 0) // output gain
    head.append(0) // channel mapping family
    out.append(makePage(packet: head, headerType: 0x02, granule: 0, serial: serial, seq: seq))
    seq += 1

    // OpusTags
    var tags = Data("OpusTags".utf8)
    let vendor = Data("dzeroth".utf8)
    appendLE32(&tags, UInt32(vendor.count))
    tags.append(vendor)
    appendLE32(&tags, 0) // user comment list length
    out.append(makePage(packet: tags, headerType: 0x00, granule: 0, serial: serial, seq: seq))
    seq += 1

    // Audio pages (20 ms = 960 granule ticks at 48 kHz)
    var granule: UInt64 = 0
    for (idx, packet) in packets.enumerated() {
      granule += 960
      let headerType: UInt8 = idx == packets.count - 1 ? 0x04 : 0x00
      out.append(makePage(packet: packet, headerType: headerType, granule: granule, serial: serial, seq: seq))
      seq += 1
    }
    return out
  }

  private static func makePage(
    packet: Data,
    headerType: UInt8,
    granule: UInt64,
    serial: UInt32,
    seq: UInt32
  ) -> Data {
    var lacing: [UInt8] = []
    var remaining = packet.count
    while remaining >= 255 {
      lacing.append(255)
      remaining -= 255
    }
    lacing.append(UInt8(remaining))

    var page = Data("OggS".utf8)
    page.append(0) // capture pattern version
    page.append(headerType)
    appendLE64(&page, granule)
    appendLE32(&page, serial)
    appendLE32(&page, seq)
    let crcOffset = page.count
    appendLE32(&page, 0) // CRC placeholder
    page.append(UInt8(lacing.count))
    page.append(contentsOf: lacing)
    page.append(packet)

    let crc = oggCrc32(page)
    page[crcOffset] = UInt8(crc & 0xFF)
    page[crcOffset + 1] = UInt8((crc >> 8) & 0xFF)
    page[crcOffset + 2] = UInt8((crc >> 16) & 0xFF)
    page[crcOffset + 3] = UInt8((crc >> 24) & 0xFF)
    return page
  }

  private static func oggCrc32(_ data: Data) -> UInt32 {
    var crc: UInt32 = 0
    for byte in data {
      crc ^= UInt32(byte) << 24
      for _ in 0..<8 {
        crc = (crc & 0x8000_0000) != 0 ? ((crc << 1) ^ 0x04C1_1DB7) : (crc << 1)
      }
    }
    return crc
  }

  private static func appendLE16(_ data: inout Data, _ v: UInt16) {
    data.append(UInt8(v & 0xFF))
    data.append(UInt8((v >> 8) & 0xFF))
  }

  private static func appendLE32(_ data: inout Data, _ v: UInt32) {
    data.append(UInt8(v & 0xFF))
    data.append(UInt8((v >> 8) & 0xFF))
    data.append(UInt8((v >> 16) & 0xFF))
    data.append(UInt8((v >> 24) & 0xFF))
  }

  private static func appendLE64(_ data: inout Data, _ v: UInt64) {
    for shift in stride(from: 0, to: 64, by: 8) {
      data.append(UInt8((v >> shift) & 0xFF))
    }
  }
}
