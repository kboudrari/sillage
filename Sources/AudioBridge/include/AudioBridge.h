#import <Foundation/Foundation.h>
#import <CoreAudio/CoreAudio.h>

NS_ASSUME_NONNULL_BEGIN
@interface SGAudioRoute : NSObject
+ (nullable instancetype)startWithProcesses:(NSArray<NSNumber *> *)processes
                                     device:(AudioDeviceID)device
                                       gain:(float)gain
                                      error:(NSError **)error NS_SWIFT_NAME(start(processes:device:gain:));
- (void)setGain:(float)gain;
- (void)stop;
@end

// Used to associate nested audio helpers with the visible application.
FOUNDATION_EXPORT pid_t SGParentPID(pid_t pid);
FOUNDATION_EXPORT NSString * _Nullable SGExecutablePath(pid_t pid);
NS_ASSUME_NONNULL_END
