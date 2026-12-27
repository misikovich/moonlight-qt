#include "latencystats.h"

#include <algorithm>
#include <cmath>
#include <cstdarg>
#include <cstdio>

using namespace Latency;

void Histogram::add(double seconds)
{
    const double ms = std::max(0.0, seconds * 1000);
    const double bucket = std::min(ms * StepsPerMs, (double)(Buckets - 1));

    m_Buckets[(size_t)bucket]++;
    m_Count++;
    m_TotalMs += ms;
    m_MaxMs = std::max(m_MaxMs, ms);
}

void Histogram::merge(const Histogram& other)
{
    for (size_t i = 0; i < m_Buckets.size(); i++) {
        m_Buckets[i] += other.m_Buckets[i];
    }
    m_Count += other.m_Count;
    m_TotalMs += other.m_TotalMs;
    m_MaxMs = std::max(m_MaxMs, other.m_MaxMs);
}

double Histogram::averageMs() const
{
    return m_Count != 0 ? m_TotalMs / m_Count : 0;
}

double Histogram::percentileMs(double part) const
{
    const uint32_t rank = (uint32_t)std::ceil(part * m_Count);
    uint32_t seen = 0;
    for (size_t i = 0; i < m_Buckets.size() - 1; i++) {
        seen += m_Buckets[i];
        if (seen >= rank) {
            return std::min((double)(i + 1) / StepsPerMs, m_MaxMs);
        }
    }
    return m_MaxMs;
}

void FrameTracker::Stats::merge(const Stats& other)
{
    onScreen.merge(other.onScreen);
    handedOver += other.handedOver;
    replaced += other.replaced;
    neverShown += other.neverShown;
    hasDisplayLink |= other.hasDisplayLink;
    complete += other.complete;
    queue += other.queue;
    waitToDraw += other.waitToDraw;
    draw += other.draw;
    waitForDisplay += other.waitForDisplay;
}

FrameTracker::Pending* FrameTracker::find(int64_t decodedUs)
{
    for (Pending& pending : m_Pending) {
        if (pending.decodedUs == decodedUs) {
            return &pending;
        }
    }
    return nullptr;
}

void FrameTracker::handedOver(int64_t decodedUs, uint64_t nowUs, double now, bool hasDisplayLink)
{
    std::lock_guard<std::mutex> lock(m_Lock);

    if (find(decodedUs) != nullptr) {
        return;
    }

    // The two clocks have different starting points, and one of them may stand still
    // while the computer sleeps. Only the age of the frame is the same on both.
    Pending& pending = m_Pending[m_NextPending];
    m_NextPending = (m_NextPending + 1) % m_Pending.size();
    pending.decodedUs = decodedUs;
    pending.decoded = now - (double)((int64_t)nowUs - decodedUs) / 1000000;
    pending.handedOver = now;
    pending.done = false;

    m_Stats.active().handedOver++;
    m_Stats.active().hasDisplayLink |= hasDisplayLink;
}

void FrameTracker::replaced(int64_t decodedUs)
{
    std::lock_guard<std::mutex> lock(m_Lock);

    Pending* pending = find(decodedUs);
    if (pending != nullptr && !pending->done) {
        pending->done = true;
        m_Stats.active().replaced++;
    }
}

FrameTracker::FramePtr FrameTracker::startDrawing(int64_t decodedUs, double now)
{
    std::lock_guard<std::mutex> lock(m_Lock);

    Pending* pending = find(decodedUs);
    if (pending == nullptr || pending->done) {
        return nullptr;
    }
    pending->done = true;

    return std::make_shared<Frame>(Frame { pending->decoded, pending->handedOver, now, 0, 0 });
}

void FrameTracker::drawn(const FramePtr& frame, double time)
{
    std::lock_guard<std::mutex> lock(m_Lock);

    frame->drawn = time;
    addSteps(*frame);
}

void FrameTracker::presented(const FramePtr& frame, double time)
{
    std::lock_guard<std::mutex> lock(m_Lock);

    if (time <= 0) {
        m_Stats.active().neverShown++;
        return;
    }

    frame->presented = time;
    m_Stats.active().onScreen.add(time - frame->decoded);
    addSteps(*frame);
}

// The GPU and the display report their times in any order
void FrameTracker::addSteps(const Frame& frame)
{
    if ((m_ReportsDrawn && frame.drawn <= 0) || frame.presented <= 0) {
        return;
    }

    Stats& stats = m_Stats.active();
    stats.complete++;
    stats.queue += frame.handedOver - frame.decoded;
    stats.waitToDraw += frame.drawing - frame.handedOver;
    if (m_ReportsDrawn) {
        stats.draw += frame.drawn - frame.drawing;
        stats.waitForDisplay += frame.presented - frame.drawn;
    }
    else {
        // Includes the drawing
        stats.waitForDisplay += frame.presented - frame.drawing;
    }
}

void FrameTracker::flip()
{
    std::lock_guard<std::mutex> lock(m_Lock);
    m_Stats.flip();
}

int FrameTracker::print(char* output, int length, Scope scope) const
{
    Stats stats;
    {
        std::lock_guard<std::mutex> lock(m_Lock);
        stats = m_Stats.get(scope);
    }

    int offset = 0;
    if (stats.onScreen.count() != 0) {
        offset += append(output + offset, length - offset,
                         "Decoded to on screen average/99th percentile: %.2f/%.2f ms\n",
                         stats.onScreen.averageMs(), stats.onScreen.percentileMs(0.99));
    }
    if (stats.complete != 0 && !m_ReportsDrawn) {
        const double toMs = 1000.0 / stats.complete;
        offset += append(output + offset, length - offset,
                         "- Queue/drawing and display wait: %.2f/%.2f ms\n",
                         (stats.queue + stats.waitToDraw) * toMs, stats.waitForDisplay * toMs);
    }
    else if (stats.complete != 0) {
        const double toMs = 1000.0 / stats.complete;
        offset += append(output + offset, length - offset,
                         "- Queue/%s/drawing/display wait: %.2f/%.2f/%.2f/%.2f ms\n",
                         stats.hasDisplayLink ? "display link" : "drawable",
                         stats.queue * toMs, stats.waitToDraw * toMs,
                         stats.draw * toMs, stats.waitForDisplay * toMs);
    }
    if (stats.hasDisplayLink) {
        offset += append(output + offset, length - offset,
                         "Frames replaced before they were drawn: %.2f%%\n",
                         100.0 * stats.replaced / std::max(stats.handedOver, 1u));
    }
    const uint32_t reported = stats.onScreen.count() + stats.neverShown;
    if (reported != 0) {
        offset += append(output + offset, length - offset,
                         "Frames drawn but never shown: %.2f%%\n",
                         100.0 * stats.neverShown / reported);
    }
    return offset;
}

int Latency::append(char* output, int length, const char* format, ...)
{
    if (length <= 0) {
        return 0;
    }

    va_list args;
    va_start(args, format);
    const int ret = vsnprintf(output, length, format, args);
    va_end(args);

    return std::max(0, std::min(ret, length - 1));
}
