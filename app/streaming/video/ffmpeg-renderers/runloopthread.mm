#include "runloopthread.h"

#include "SDL_compat.h"

#import <Foundation/Foundation.h>

RunLoopThread::RunLoopThread(const char* name)
    : m_Name(name),
      m_Started(dispatch_semaphore_create(0)),
      m_RunLoop(nullptr),
      m_Stopping(false)
{
    pthread_attr_t attr;
    pthread_attr_init(&attr);
    pthread_attr_set_qos_class_np(&attr, QOS_CLASS_USER_INTERACTIVE, 0);
    const int err = pthread_create(&m_Thread, &attr, run, this);
    pthread_attr_destroy(&attr);

    if (err != 0) {
        SDL_LogError(SDL_LOG_CATEGORY_APPLICATION,
                     "Failed to create %s thread: %d",
                     name, err);
        return;
    }

    // Wait until there is a run loop for perform()
    dispatch_semaphore_wait(m_Started, DISPATCH_TIME_FOREVER);
}

RunLoopThread::~RunLoopThread()
{
    if (isRunning()) {
        perform(^{
            m_Stopping = true;
            CFRunLoopStop(CFRunLoopGetCurrent());
        });
        pthread_join(m_Thread, nullptr);
        CFRelease(m_RunLoop);
    }
    dispatch_release(m_Started);
}

bool RunLoopThread::isRunning() const
{
    return m_RunLoop != nullptr;
}

void RunLoopThread::perform(dispatch_block_t block)
{
    CFRunLoopPerformBlock(m_RunLoop, kCFRunLoopDefaultMode, block);
    CFRunLoopWakeUp(m_RunLoop);
}

void* RunLoopThread::run(void* context)
{ @autoreleasepool {
    RunLoopThread* me = reinterpret_cast<RunLoopThread*>(context);
    pthread_setname_np(me->m_Name);

    // A run loop without any source would return right away
    CFRunLoopSourceContext sourceContext = {};
    sourceContext.perform = [](void*) {};
    CFRunLoopSourceRef source = CFRunLoopSourceCreate(kCFAllocatorDefault, 0, &sourceContext);
    CFRunLoopAddSource(CFRunLoopGetCurrent(), source, kCFRunLoopDefaultMode);

    me->m_RunLoop = (CFRunLoopRef)CFRetain(CFRunLoopGetCurrent());
    dispatch_semaphore_signal(me->m_Started);

    while (!me->m_Stopping) {
        // Return after each event to free what it autoreleased
        @autoreleasepool {
            CFRunLoopRunInMode(kCFRunLoopDefaultMode, 1e10, true);
        }
    }

    CFRunLoopRemoveSource(CFRunLoopGetCurrent(), source, kCFRunLoopDefaultMode);
    CFRelease(source);
    return nullptr;
}}
