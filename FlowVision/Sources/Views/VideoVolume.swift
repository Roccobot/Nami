//
//  VideoVolume.swift
//  Nami
//
//  The volume of a video goes up to 200%. Up to 100% it is the volume of AVPlayer; above, the player
//  stays at 100% and each item gets a tap that multiplies its samples. A limiter keeps them under full
//  scale, so a loud passage comes out lower than asked and not distorted. An item has its tap only
//  from the first time the volume goes above 100%: below, the sound is the one of the file.
//

import AVFoundation
import MediaToolbox

/// Makes the sound of the items of a player louder than they are.
final class VideoBoost {
    /// The loudest volume: 200%.
    static let most: Float = 2

    /// How many times louder, from 1 to `most`. Written here, read by the thread of the sound.
    var gain: Float {
        get { level.pointee }
        set { level.pointee = min(max(newValue, 1), Self.most) }
    }

    private let level: UnsafeMutablePointer<Float>

    init() {
        level = .allocate(capacity: 1)
        level.initialize(to: 1)
    }

    /// Gives a tap to the items that have none, once the gain is above 1.
    func prepare(_ items: [AVPlayerItem]) {
        guard gain > 1 else { return }
        for item in items where item.audioMix == nil { item.audioMix = mix(for: item.asset) }
    }

    /// A tap belongs to one item: the copies that repeat a video have one each.
    func mix(for asset: AVAsset) -> AVAudioMix? {
        let inputs = asset.tracks(withMediaType: .audio).compactMap { track -> AVAudioMixInputParameters? in
            guard let tap = makeTap() else { return nil }
            let input = AVMutableAudioMixInputParameters(track: track)
            input.audioTapProcessor = tap
            return input
        }
        guard !inputs.isEmpty else { return nil }
        let mix = AVMutableAudioMix()
        mix.inputParameters = inputs
        return mix
    }

    private func makeTap() -> MTAudioProcessingTap? {
        var callbacks = MTAudioProcessingTapCallbacks(
            version: kMTAudioProcessingTapCallbacksVersion_0,
            clientInfo: Unmanaged.passRetained(VideoLimiter(boost: self)).toOpaque(),
            init: { _, client, storage in storage.pointee = client },
            finalize: { tap in Unmanaged<VideoLimiter>.fromOpaque(MTAudioProcessingTapGetStorage(tap)).release() },
            prepare: { tap, _, format in VideoLimiter.of(tap).prepare(format.pointee) },
            unprepare: nil,
            process: { tap, frames, _, buffers, framesOut, flagsOut in
                guard MTAudioProcessingTapGetSourceAudio(tap, frames, buffers, flagsOut, nil, framesOut) == noErr else { return }
                VideoLimiter.of(tap).run(UnsafeMutableAudioBufferListPointer(buffers), frames: framesOut.pointee)
            })
        var tap: MTAudioProcessingTap?
        guard MTAudioProcessingTapCreate(kCFAllocatorDefault, &callbacks, kMTAudioProcessingTapCreationFlag_PostEffects, &tap) == noErr else {
            callbacks.clientInfo.map { Unmanaged<VideoLimiter>.fromOpaque($0).release() }
            return nil
        }
        return tap
    }

    deinit { level.deallocate() }
}

/// What a tap does to the samples. Only the thread of the sound uses it, after it is made.
private final class VideoLimiter {
    /// As loud as a sample may be: a little under full scale.
    private static let ceiling: Float = 0.97

    /// Kept, so that its gain is there as long as the tap is.
    private let boost: VideoBoost
    private var gain: Float = 1
    private var reduction: Float = 1
    private var isReadable = false
    private var rampPerSample: Float = 0.001
    private var releasePerSample: Float = 0.0001

    init(boost: VideoBoost) { self.boost = boost }

    static func of(_ tap: MTAudioProcessingTap) -> VideoLimiter {
        Unmanaged<VideoLimiter>.fromOpaque(MTAudioProcessingTapGetStorage(tap)).takeUnretainedValue()
    }

    func prepare(_ format: AudioStreamBasicDescription) {
        isReadable = format.mFormatID == kAudioFormatLinearPCM && format.mFormatFlags & kAudioFormatFlagIsFloat != 0 && format.mBitsPerChannel == 32
        let rate = Float(max(format.mSampleRate, 8000))
        // A new gain comes in over 20 ms, without a click; the limiter lets go in a fifth of a second
        rampPerSample = 1 / (0.02 * rate)
        releasePerSample = 1 - exp(-1 / (0.2 * rate))
        gain = boost.gain
        reduction = 1
    }

    func run(_ buffers: UnsafeMutableAudioBufferListPointer, frames: CMItemCount) {
        let target = boost.gain
        guard isReadable, frames > 0, target > 1 || gain > 1 || reduction < 0.999 else { return }
        for frame in 0..<frames {
            gain = gain < target ? min(target, gain + rampPerSample) : max(target, gain - rampPerSample)
            // The loudest channel decides for all of them, so the sound doesn't move to a side
            var peak: Float = 0
            for buffer in buffers {
                guard let samples = buffer.mData?.assumingMemoryBound(to: Float.self) else { continue }
                let channels = Int(buffer.mNumberChannels)
                for channel in 0..<channels { peak = max(peak, abs(samples[frame * channels + channel])) }
            }
            let allowed = peak * gain > Self.ceiling ? Self.ceiling / (peak * gain) : 1
            reduction = allowed < reduction ? allowed : reduction + (allowed - reduction) * releasePerSample
            let factor = gain * reduction
            for buffer in buffers {
                guard let samples = buffer.mData?.assumingMemoryBound(to: Float.self) else { continue }
                let channels = Int(buffer.mNumberChannels)
                for channel in 0..<channels { samples[frame * channels + channel] *= factor }
            }
        }
    }
}
