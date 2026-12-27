#pragma once

#include <array>
#include <cstdint>
#include <memory>
#include <mutex>

namespace Latency {

enum class Scope {
    Recent, // The last one to two seconds, for the performance overlay
    Total,  // Everything, for the log
};

// Durations in steps of 0.1 ms
class Histogram
{
public:
    void add(double seconds);
    void merge(const Histogram& other);

    uint32_t count() const { return m_Count; }
    double averageMs() const;

    // The duration that this part of the samples doesn't exceed, such as 0.99
    double percentileMs(double part) const;

private:
    // The last one holds everything that is longer
    enum { StepsPerMs = 10, Buckets = 200 * StepsPerMs + 1 };

    std::array<uint32_t, Buckets> m_Buckets{};
    uint32_t m_Count = 0;
    double m_TotalMs = 0;
    double m_MaxMs = 0;
};

// Collects statistics in windows that flip() ends, like the ones of VIDEO_STATS
template<typename T>
class Windows
{
public:
    T& active() { return m_Active; }

    void flip()
    {
        m_Total.merge(m_Active);
        m_Last = m_Active;
        m_Active = T();
    }

    T get(Scope scope) const
    {
        T stats = scope == Scope::Recent ? m_Last : m_Total;
        stats.merge(m_Active);
        return stats;
    }

private:
    T m_Active;
    T m_Last;
    T m_Total;
};

// Follows video frames from the decoder to the screen.
//
// The renderer has to share the ownership with everything that reports a time later,
// because the display may do so after the renderer is gone. All functions can be called
// on any thread. Times are in seconds, on the clock that the renderer gets the
// presentation times from.
class FrameTracker
{
public:
    // Some renderers can't tell when the GPU is done, and never call drawn()
    explicit FrameTracker(bool reportsDrawn = true) : m_ReportsDrawn(reportsDrawn) {}

    struct Frame
    {
        double decoded;
        double handedOver;
        double drawing;
        double drawn;     // 0 until it is known
        double presented; // 0 until it is known
    };
    typedef std::shared_ptr<Frame> FramePtr;

    // The renderer got this frame. decodedUs identifies it from here on, and nowUs is
    // the current time on the same clock. Ignored if this is an older frame again.
    void handedOver(int64_t decodedUs, uint64_t nowUs, double now, bool hasDisplayLink);

    // A newer frame took the place of this one before it was drawn
    void replaced(int64_t decodedUs);

    // Returns nullptr if this frame was drawn before
    FramePtr startDrawing(int64_t decodedUs, double now);

    // The GPU is done with it. The time is 0 if it failed.
    void drawn(const FramePtr& frame, double time);

    // It is on the screen. The time is 0 if it never was.
    void presented(const FramePtr& frame, double time);

    void flip();

    // Appends lines to a string at output, and returns their length.
    // Leaves out everything that wasn't measured.
    int print(char* output, int length, Scope scope) const;

private:
    struct Stats
    {
        Histogram onScreen;
        uint32_t handedOver = 0;
        uint32_t replaced = 0;
        uint32_t neverShown = 0;
        bool hasDisplayLink = false;

        // Totals of the frames where every step is known
        uint32_t complete = 0;
        double queue = 0;
        double waitToDraw = 0;
        double draw = 0;
        double waitForDisplay = 0;

        void merge(const Stats& other);
    };

    struct Pending
    {
        int64_t decodedUs = -1;
        double decoded = 0;
        double handedOver = 0;
        bool done = false; // Drawn or replaced
    };

    Pending* find(int64_t decodedUs);
    void addSteps(const Frame& frame);

    const bool m_ReportsDrawn;
    mutable std::mutex m_Lock;
    Windows<Stats> m_Stats;

    // At most one frame waits to be drawn, the others are only there to recognize them
    std::array<Pending, 8> m_Pending;
    size_t m_NextPending = 0;
};

// Like snprintf(), but returns the number of characters that were written
int append(char* output, int length, const char* format, ...)
#ifdef __GNUC__
    __attribute__((format(printf, 3, 4)))
#endif
    ;

}
