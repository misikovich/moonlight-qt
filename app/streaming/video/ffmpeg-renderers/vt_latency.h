#pragma once

#include "streaming/video/latencystats.h"

#import <Metal/Metal.h>
#import <QuartzCore/QuartzCore.h>

// Reports when the GPU is done with this frame and when it is on the screen.
// Must be called before the drawable is presented. Does nothing if frame is nullptr.
//
// NB: The arguments are copies on purpose. The handlers run on threads of the system,
// maybe after the renderer is gone, and a block doesn't copy what a reference refers to.
void trackPresentation(std::shared_ptr<Latency::FrameTracker> tracker, Latency::FrameTracker::FramePtr frame,
                       id<MTLCommandBuffer> commandBuffer, id<CAMetalDrawable> drawable);
