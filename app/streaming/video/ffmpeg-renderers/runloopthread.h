#pragma once

#include <CoreFoundation/CoreFoundation.h>
#include <dispatch/dispatch.h>
#include <pthread.h>

// A thread with a run loop for work that must not wait for the main thread,
// or make it wait. It has the same priority as the main thread.
class RunLoopThread
{
public:
    explicit RunLoopThread(const char* name);

    // Finishes the blocks that were passed to perform() and waits for the thread.
    // This must not be called on the thread itself.
    ~RunLoopThread();

    RunLoopThread(const RunLoopThread&) = delete;
    RunLoopThread& operator=(const RunLoopThread&) = delete;

    // False if the thread couldn't be created. Nothing else works then.
    bool isRunning() const;

    // Runs a block on the thread, in the order of the calls. Doesn't wait for it.
    void perform(dispatch_block_t block);

private:
    static void* run(void* context);

    const char* m_Name;
    pthread_t m_Thread;
    dispatch_semaphore_t m_Started;
    CFRunLoopRef m_RunLoop;
    bool m_Stopping; // Only used on the thread
};
