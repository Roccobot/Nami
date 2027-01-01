// Checks of the volume above 100% (VideoVolume.swift), made by Tests/run_video_volume_checks.py: a tone
// at three levels, a second each, is read through the tap of AVFoundation as a video plays it. No
// sound comes out of the computer.

import AVFoundation

var failures = 0
func check(_ passed: Bool, _ name: String, _ detail: String = "") {
    if !passed { failures += 1 }
    print("  \(passed ? "ok  " : "FAIL") \(name)\(detail.isEmpty ? "" : ": \(detail)")")
}

let url = URL(fileURLWithPath: CommandLine.arguments[1]).appendingPathComponent("tone.m4a"), rate = 48000, sides = 2
let levels: [Float] = [0.1, 0.4, 0.9]
do {
    let format = AVAudioFormat(standardFormatWithSampleRate: Double(rate), channels: AVAudioChannelCount(sides))!
    let file = try AVAudioFile(forWriting: url, settings: [AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: rate, AVNumberOfChannelsKey: sides, AVEncoderBitRateKey: 256000])
    let tone = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(rate * levels.count))!
    tone.frameLength = tone.frameCapacity
    // The second channel is half as loud: what a limiter must keep so
    for frame in 0..<Int(tone.frameLength) {
        for side in 0..<sides { tone.floatChannelData![side][frame] = levels[frame / rate] / Float(side + 1) * sin(Float(frame) * 2 * .pi * 440 / Float(rate)) }
    }
    try file.write(from: tone)
}

/// The samples as a player gives them out, with a gain or with no tap at all.
func samples(_ gain: Float?) -> [Float] {
    let asset = AVURLAsset(url: url), reader = try! AVAssetReader(asset: asset)
    let output = AVAssetReaderAudioMixOutput(audioTracks: asset.tracks(withMediaType: .audio), audioSettings: [
        AVFormatIDKey: kAudioFormatLinearPCM, AVLinearPCMIsFloatKey: true, AVLinearPCMBitDepthKey: 32, AVLinearPCMIsNonInterleaved: false])
    let boost = VideoBoost()
    if let gain = gain { boost.gain = gain; output.audioMix = boost.mix(for: asset) }
    reader.add(output)
    reader.startReading()
    var all: [Float] = []
    while let buffer = output.copyNextSampleBuffer(), let data = CMSampleBufferGetDataBuffer(buffer) {
        var part = [Float](repeating: 0, count: CMBlockBufferGetDataLength(data) / 4)
        CMBlockBufferCopyDataBytes(data, atOffset: 0, dataLength: part.count * 4, destination: &part)
        all += part
    }
    return all
}

/// The peak of a channel in the middle of each second.
func peaks(_ samples: [Float], side: Int = 0) -> [Float] {
    levels.indices.map { second in
        stride(from: (second * rate + rate * 3 / 10) * sides + side, to: (second * rate + rate * 8 / 10) * sides, by: sides).map { abs(samples[$0]) }.max() ?? 0
    }
}

print("Volume above 100%")
let plain = samples(nil), original = peaks(plain)
check(plain.count >= rate * levels.count * sides && zip(original, levels).allSatisfy { abs($0 - $1) < 0.03 }, "the tone is read at its three levels", "\(original)")
check(samples(1) == plain, "at 100% the samples are those of the file")
for gain in [1.5, 2, 5] as [Float] {
    let kept = min(gain, VideoBoost.most), louder = samples(gain), left = peaks(louder), right = peaks(louder, side: 1)
    check(zip(left, original).allSatisfy { abs($0 - min($1 * kept, 0.97)) < 0.03 }, "at \(Int(gain * 100))% each level is \(kept) times as loud, or as loud as it can be", "\(left)")
    check(louder.map(abs).max() ?? 1 <= 0.975, "at \(Int(gain * 100))% nothing reaches full scale", "\(louder.map(abs).max() ?? 1)")
    check(zip(left, right).allSatisfy { abs($1 / $0 - 0.5) < 0.05 }, "at \(Int(gain * 100))% the sound doesn't move to a side", "\(right)")
}
print(failures == 0 ? "All passed" : "\(failures) failed")
exit(failures == 0 ? 0 : 1)
