#import "AudioBridge.h"
#import <AudioUnit/AudioUnit.h>
#import <CoreAudio/AudioHardwareTapping.h>
#import <CoreAudio/CATapDescription.h>
#import <libproc.h>
#include "StereoPipe.hpp"

pid_t SGParentPID(pid_t pid) {
    proc_bsdinfo info{};
    return proc_pidinfo(pid, PROC_PIDTBSDINFO, 0, &info, sizeof(info)) == sizeof(info) ? info.pbi_ppid : 0;
}
NSString *SGExecutablePath(pid_t pid) {
    char path[PROC_PIDPATHINFO_MAXSIZE];
    return proc_pidpath(pid, path, sizeof(path)) > 0 ? [NSString stringWithUTF8String:path] : nil;
}

namespace {
template<class T>
OSStatus readValue(AudioObjectID object, AudioObjectPropertySelector selector, T &value,
                   AudioObjectPropertyScope scope = kAudioObjectPropertyScopeGlobal) {
    AudioObjectPropertyAddress address{selector, scope, kAudioObjectPropertyElementMain};
    UInt32 size = sizeof(value);
    return AudioObjectGetPropertyData(object, &address, 0, nullptr, &size, &value);
}

OSStatus capture(AudioDeviceID, const AudioTimeStamp *, const AudioBufferList *input,
                 const AudioTimeStamp *, AudioBufferList *, const AudioTimeStamp *, void *context) {
    static_cast<StereoPipe *>(context)->capture(input);
    return noErr;
}

OSStatus render(void *context, AudioUnitRenderActionFlags *, const AudioTimeStamp *,
                UInt32, UInt32 frames, AudioBufferList *buffers) {
    if (!buffers || buffers->mNumberBuffers != 1) return kAudio_ParamError;
    auto &b = buffers->mBuffers[0];
    if (!b.mData || !b.mNumberChannels || size_t(frames) * b.mNumberChannels * sizeof(float) > b.mDataByteSize)
        return kAudio_ParamError;
    static_cast<StereoPipe *>(context)->render(static_cast<float *>(b.mData), frames, b.mNumberChannels);
    return noErr;
}
}

@implementation SGAudioRoute {
    AudioObjectID _tap;
    AudioDeviceID _aggregate;
    AudioDeviceIOProcID _captureProc;
    AudioUnit _output;
    StereoPipe _pipe;
}

+ (instancetype)startWithProcesses:(NSArray<NSNumber *> *)processes device:(AudioDeviceID)device gain:(float)gain error:(NSError **)error {
    SGAudioRoute *route = [[self alloc] init];
    NSString *stage = nil;
    OSStatus status = [route connect:processes device:device gain:gain stage:&stage];
    if (status == noErr) return route;
    [route stop];
    NSString *message = [NSString stringWithFormat:@"%@ (Core Audio %d).", stage, (int)status];
    if (error) *error = [NSError errorWithDomain:@"Sillage.Audio" code:status
                                        userInfo:@{NSLocalizedDescriptionKey:message}];
    return nil;
}

- (OSStatus)connect:(NSArray<NSNumber *> *)processes device:(AudioDeviceID)device gain:(float)gain stage:(NSString **)stage {
    *stage = @"Audio capture unavailable. Check system audio recording permission";
    if (!processes.count) return kAudio_ParamError;
    CATapDescription *tap = [[CATapDescription alloc] initStereoMixdownOfProcesses:processes];
    tap.name = @"Sillage";
    tap.privateTap = YES;
    tap.muteBehavior = CATapMutedWhenTapped;
    OSStatus status = AudioHardwareCreateProcessTap(tap, &_tap);
    if (status) return status;

    *stage = @"Could not create a private audio input";
    CFStringRef tapUID = nullptr;
    status = readValue(_tap, kAudioTapPropertyUID, tapUID);
    if (status || !tapUID) return status ?: kAudio_ParamError;
    NSDictionary *composition = @{
        @kAudioAggregateDeviceNameKey: @"Sillage · capture",
        @kAudioAggregateDeviceUIDKey: [@"audio.sillage.capture." stringByAppendingString:NSUUID.UUID.UUIDString],
        @kAudioAggregateDeviceIsPrivateKey: @YES,
        @kAudioAggregateDeviceTapAutoStartKey: @NO,
        @kAudioAggregateDeviceTapListKey: @[@{@kAudioSubTapUIDKey: CFBridgingRelease(tapUID),
                                               @kAudioSubTapDriftCompensationKey: @YES}]
    };
    status = AudioHardwareCreateAggregateDevice((__bridge CFDictionaryRef)composition, &_aggregate);
    if (status) return status;
    *stage = @"Unsupported capture format";
    AudioStreamID stream = 0;
    // HAL may publish the new aggregate before its input stream becomes available.
    for (int attempt = 0; attempt < 30 && !stream; ++attempt) {
        status = readValue(_aggregate, kAudioDevicePropertyStreams, stream, kAudioObjectPropertyScopeInput);
        if (status || !stream) { stream = 0; [NSThread sleepForTimeInterval:0.02]; }
    }
    if (!stream) return status ?: kAudioHardwareBadStreamError;
    AudioStreamBasicDescription source{};
    status = readValue(stream, kAudioStreamPropertyVirtualFormat, source);
    if (status) return status;
    if (source.mFormatID != kAudioFormatLinearPCM || !(source.mFormatFlags & kAudioFormatFlagIsFloat) ||
        source.mBitsPerChannel != 32 || source.mSampleRate <= 0) return kAudioUnitErr_FormatNotSupported;

    *stage = @"Could not open the output device";
    AudioComponentDescription hal{kAudioUnitType_Output, kAudioUnitSubType_HALOutput,
                                  kAudioUnitManufacturer_Apple, 0, 0};
    auto component = AudioComponentFindNext(nullptr, &hal);
    if (!component) return kAudioUnitErr_FailedInitialization;
    status = AudioComponentInstanceNew(component, &_output);
    if (status) return status;
    status = AudioUnitSetProperty(_output, kAudioOutputUnitProperty_CurrentDevice,
                                  kAudioUnitScope_Global, 0, &device, sizeof(device));
    if (status) return status;
    AudioStreamBasicDescription sink{};
    UInt32 size = sizeof(sink);
    status = AudioUnitGetProperty(_output, kAudioUnitProperty_StreamFormat, kAudioUnitScope_Output, 0, &sink, &size);
    if (status) return status;
    if (sink.mSampleRate <= 0 || sink.mChannelsPerFrame == 0) return kAudioUnitErr_FormatNotSupported;
    const auto channels = std::min<UInt32>(2, sink.mChannelsPerFrame);
    AudioStreamBasicDescription client{sink.mSampleRate, kAudioFormatLinearPCM, kAudioFormatFlagsNativeFloatPacked,
                                      channels * 4, 1, channels * 4, channels, 32, 0};
    status = AudioUnitSetProperty(_output, kAudioUnitProperty_StreamFormat, kAudioUnitScope_Input, 0,
                                  &client, sizeof(client));
    if (status) return status;
    UInt32 inputBlock = 512, outputBlock = 512;
    readValue(_aggregate, kAudioDevicePropertyBufferFrameSize, inputBlock);
    readValue(device, kAudioDevicePropertyBufferFrameSize, outputBlock);
    _pipe.configure(source.mSampleRate, sink.mSampleRate, inputBlock, outputBlock, gain);
    AURenderCallbackStruct callback{render, &_pipe};
    status = AudioUnitSetProperty(_output, kAudioUnitProperty_SetRenderCallback, kAudioUnitScope_Input, 0,
                                  &callback, sizeof(callback));
    if (status) return status;
    status = AudioUnitInitialize(_output);
    if (status) return status;
    status = AudioOutputUnitStart(_output);
    if (status) return status;
    // Start capture last: the original output stays audible until the sink is ready.
    *stage = @"Could not start capture. Check Sillage’s audio permission in System Settings";
    status = AudioDeviceCreateIOProcID(_aggregate, capture, &_pipe, &_captureProc);
    if (status) return status;
    return AudioDeviceStart(_aggregate, _captureProc);
}

- (void)setGain:(float)gain { _pipe.setGain(gain); }

- (void)stop {
    if (_captureProc) {
        AudioDeviceStop(_aggregate, _captureProc);
        AudioDeviceDestroyIOProcID(_aggregate, _captureProc);
        _captureProc = nullptr;
    }
    if (_output) {
        AudioOutputUnitStop(_output);
        AudioUnitUninitialize(_output);
        AudioComponentInstanceDispose(_output);
        _output = nullptr;
    }
    if (_aggregate) { AudioHardwareDestroyAggregateDevice(_aggregate); _aggregate = 0; }
    if (_tap) { AudioHardwareDestroyProcessTap(_tap); _tap = 0; }
}
- (void)dealloc { [self stop]; }
@end
