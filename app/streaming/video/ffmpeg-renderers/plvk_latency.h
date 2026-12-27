#pragma once

#include <QtGlobal>

#include "streaming/video/latencystats.h"

#include "SDL_compat.h"

#include <cstdint>
#include <memory>

// Follows the frames of the Vulkan renderer until they are on the screen.
//
// Vulkan itself can't do this well on macOS: VK_GOOGLE_display_timing in MoltenVK gives
// frames that were never shown the current time. So this takes the Metal drawables from
// the layer that MoltenVK draws to. On other platforms, it does nothing.
class PlVkLatency
{
public:
#ifdef Q_OS_DARWIN
    ~PlVkLatency();

    // Call it on the main thread, after SDL created the Vulkan surface of this window
    void attach(SDL_Window* window);

    // The renderer got this frame, and draws it into the current swapchain image
    void startDrawing(int64_t decodedUs);

    // Call it right before the current swapchain image is presented
    void present();

    // Returns nullptr if there is nothing to measure with
    std::shared_ptr<Latency::FrameTracker> getFrameTracker() const { return m_Tracker; }

private:
    std::shared_ptr<Latency::FrameTracker> m_Tracker;
    Latency::FrameTracker::FramePtr m_Frame;
    /* DrawableSlot */ void* m_Slot = nullptr;
#else
    void attach(SDL_Window*) {}
    void startDrawing(int64_t) {}
    void present() {}
    std::shared_ptr<Latency::FrameTracker> getFrameTracker() const { return nullptr; }
#endif
};
