#include "vt_latency.h"

void trackPresentation(std::shared_ptr<Latency::FrameTracker> tracker, Latency::FrameTracker::FramePtr frame,
                       id<MTLCommandBuffer> commandBuffer, id<CAMetalDrawable> drawable)
{
    if (frame == nullptr) {
        return;
    }

    // Both times are on the clock of CACurrentMediaTime()
    [commandBuffer addCompletedHandler:^(id<MTLCommandBuffer> buffer) {
        tracker->drawn(frame, buffer.GPUEndTime);
    }];
    [drawable addPresentedHandler:^(id<MTLDrawable> presentedDrawable) {
        tracker->presented(frame, presentedDrawable.presentedTime);
    }];
}
