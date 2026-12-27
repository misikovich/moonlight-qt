#pragma once

#include <QtGlobal>

#include "SDL_compat.h"
#include "streaming/video/latencystats.h"

// Measures how long mouse and keyboard events wait for the main thread, from the
// time that the system gave them to the time that our event loop handles them.
//
// macOS merges mouse moves while the main thread is busy, and gives them the time of
// the last one. The merged ones are missing here, so the delay of moves reads too low then.
//
// Only macOS can do this so far. Elsewhere, nothing is measured or shown.
namespace InputDelay {

#ifdef Q_OS_DARWIN

// Call these on the main thread
void start();
void stop();
void handled(const SDL_Event& event);

// Any thread. These work like the ones of Latency::FrameTracker.
void flip();
int print(char* output, int length, Latency::Scope scope);
void reset();

#else

inline void start() {}
inline void stop() {}
inline void handled(const SDL_Event&) {}
inline void flip() {}
inline int print(char*, int, Latency::Scope) { return 0; }
inline void reset() {}

#endif

}
