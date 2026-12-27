#include "inputdelay.h"

#import <AppKit/AppKit.h>
#import <QuartzCore/QuartzCore.h>

#include <pthread.h>

#include <deque>

// SDL's timestamps can't be used for this. SDL 2 takes the time when it queues the event.
// SDL 3 (below sdl2-compat) starts from the time of the NSEvent, but on its own clock, which
// it sets by the fastest event so far. That hides any delay that all events have, and
// sdl2-compat rounds the rest to milliseconds. So we take the time from the NSEvent.

namespace {

struct Stats
{
    Latency::Histogram delay;

    void merge(const Stats& other)
    {
        delay.merge(other.delay);
    }
};

// In the event queue of SDL
struct QueuedEvent
{
    Uint32 type;
    Uint32 sdlTimestamp;
    NSTimeInterval systemTime;
};

std::mutex s_Lock;
Latency::Windows<Stats> s_Stats;

// Main thread only
std::deque<QueuedEvent> s_Queue;
NSTimeInterval s_LastSystemTime;

bool isInput(Uint32 type)
{
    switch (type) {
    case SDL_KEYDOWN:
    case SDL_KEYUP:
    case SDL_MOUSEMOTION:
    case SDL_MOUSEBUTTONDOWN:
    case SDL_MOUSEBUTTONUP:
    case SDL_MOUSEWHEEL:
        return true;
    default:
        return false;
    }
}

// Whether SDL makes this type of event from that type of NSEvent
bool isSource(NSEventType source, Uint32 type)
{
    switch (source) {
    case NSEventTypeKeyDown:
    case NSEventTypeKeyUp:
    case NSEventTypeFlagsChanged:
        return type == SDL_KEYDOWN || type == SDL_KEYUP;
    case NSEventTypeMouseMoved:
    case NSEventTypeLeftMouseDragged:
    case NSEventTypeRightMouseDragged:
    case NSEventTypeOtherMouseDragged:
        return type == SDL_MOUSEMOTION;
    case NSEventTypeLeftMouseDown:
    case NSEventTypeRightMouseDown:
    case NSEventTypeOtherMouseDown:
        return type == SDL_MOUSEBUTTONDOWN;
    case NSEventTypeLeftMouseUp:
    case NSEventTypeRightMouseUp:
    case NSEventTypeOtherMouseUp:
        return type == SDL_MOUSEBUTTONUP;
    case NSEventTypeScrollWheel:
        return type == SDL_MOUSEWHEEL;
    default:
        return false;
    }
}

// SDL calls this while it handles the NSEvent, right before it queues its own event
int SDLCALL eventWatch(void*, SDL_Event* event)
{
    if (!isInput(event->type) || !pthread_main_np()) {
        return 0;
    }

    // Events that don't come from the system, such as our own, find an NSEvent here that has
    // another type or was used already.
    NSEvent* source = [NSApp currentEvent];
    if (source == nil || !isSource(source.type, event->type) || source.timestamp == s_LastSystemTime) {
        return 0;
    }
    s_LastSystemTime = source.timestamp;

    // Something else may remove events from the queue of SDL
    if (s_Queue.size() == 1024) {
        s_Queue.pop_front();
    }
    s_Queue.push_back({ event->type, event->common.timestamp, source.timestamp });
    return 0;
}

}

void InputDelay::start()
{
    s_Queue.clear();
    SDL_AddEventWatch(eventWatch, nullptr);
}

void InputDelay::stop()
{
    SDL_DelEventWatch(eventWatch, nullptr);
    s_Queue.clear();
}

void InputDelay::handled(const SDL_Event& event)
{
    if (!isInput(event.type)) {
        return;
    }

    for (size_t i = 0; i < s_Queue.size(); i++) {
        if (s_Queue[i].type == event.type && s_Queue[i].sdlTimestamp == event.common.timestamp) {
            // NSEvent and CACurrentMediaTime() use the same clock, the time since startup without sleep
            const double delay = CACurrentMediaTime() - s_Queue[i].systemTime;

            // The events before this one were dropped by something else
            s_Queue.erase(s_Queue.begin(), s_Queue.begin() + i + 1);

            std::lock_guard<std::mutex> lock(s_Lock);
            s_Stats.active().delay.add(delay);
            return;
        }
    }
}

void InputDelay::flip()
{
    std::lock_guard<std::mutex> lock(s_Lock);
    s_Stats.flip();
}

int InputDelay::print(char* output, int length, Latency::Scope scope)
{
    Stats stats;
    {
        std::lock_guard<std::mutex> lock(s_Lock);
        stats = s_Stats.get(scope);
    }
    if (stats.delay.count() == 0) {
        return 0;
    }

    return Latency::append(output, length,
                           "Input dispatch delay average/99th percentile: %.2f/%.2f ms\n",
                           stats.delay.averageMs(), stats.delay.percentileMs(0.99));
}

void InputDelay::reset()
{
    std::lock_guard<std::mutex> lock(s_Lock);
    s_Stats = {};
}
