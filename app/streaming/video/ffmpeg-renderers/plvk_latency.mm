#include "plvk_latency.h"
#include "vt_latency.h"

#include <Limelight.h>
#include "SDL_syswm.h"

#import <AppKit/AppKit.h>
#import <QuartzCore/QuartzCore.h>
#import <objc/runtime.h>

// Holds the drawable that the layer gave out last
@interface DrawableSlot : NSObject
- (void)put:(id<CAMetalDrawable>)drawable;
- (id<CAMetalDrawable>)take;
@end

@implementation DrawableSlot {
    id<CAMetalDrawable> m_Drawable;
}

- (void)put:(id<CAMetalDrawable>)drawable
{
    id<CAMetalDrawable> oldDrawable;
    @synchronized(self) {
        oldDrawable = m_Drawable;
        m_Drawable = [drawable retain];
    }
    [oldDrawable release];
}

- (id<CAMetalDrawable>)take
{
    @synchronized(self) {
        id<CAMetalDrawable> drawable = m_Drawable;
        m_Drawable = nil;
        return [drawable autorelease];
    }
}

- (void)dealloc
{
    [m_Drawable release];
    [super dealloc];
}

@end

// SDL creates the layer and MoltenVK takes the drawables, so the layer becomes one of
// this class later on. For that, it must not have any instance variables.
@interface DrawableTrackingLayer : CAMetalLayer
@end

static const char k_SlotKey = 0;

@implementation DrawableTrackingLayer

- (id<CAMetalDrawable>)nextDrawable
{
    DrawableSlot* slot = objc_getAssociatedObject(self, &k_SlotKey);

    // This may wait until a drawable is free, so don't keep the last one from it
    [slot put:nil];
    id<CAMetalDrawable> drawable = [super nextDrawable];
    [slot put:drawable];
    return drawable;
}

@end

PlVkLatency::~PlVkLatency()
{
    // The layer may live on, but nothing takes its drawables from here on
    [(DrawableSlot*)m_Slot put:nil];
    [(DrawableSlot*)m_Slot release];
}

void PlVkLatency::attach(SDL_Window* window)
{ @autoreleasepool {
    SDL_SysWMinfo info;
    SDL_VERSION(&info.version);
    if (m_Slot != nullptr || !SDL_GetWindowWMInfo(window, &info) || info.subsystem != SDL_SYSWM_COCOA) {
        return;
    }

    // SDL adds a view for each surface and keeps the old ones, so ours is the last one
    CALayer* layer = nil;
    for (NSView* view in info.info.cocoa.window.contentView.subviews) {
        if ([view.layer isKindOfClass:[CAMetalLayer class]]) {
            layer = view.layer;
        }
    }

    // Leave it alone if something else changed its class, such as key-value observing
    const Class layerClass = layer != nil ? object_getClass(layer) : nil;
    if (layerClass != [CAMetalLayer class] && layerClass != [DrawableTrackingLayer class]) {
        SDL_LogWarn(SDL_LOG_CATEGORY_APPLICATION,
                    "Can't measure the latency to the screen: unexpected layer %s",
                    layer != nil ? object_getClassName(layer) : "(none)");
        return;
    }

    DrawableSlot* slot = [[DrawableSlot alloc] init];
    objc_setAssociatedObject(layer, &k_SlotKey, slot, OBJC_ASSOCIATION_RETAIN);
    object_setClass(layer, [DrawableTrackingLayer class]);

    m_Slot = slot;
    m_Tracker = std::make_shared<Latency::FrameTracker>(false);
}}

void PlVkLatency::startDrawing(int64_t decodedUs)
{
    if (m_Tracker == nullptr) {
        return;
    }

    const double now = CACurrentMediaTime();
    m_Tracker->handedOver(decodedUs, LiGetMicroseconds(), now, false);
    m_Frame = m_Tracker->startDrawing(decodedUs, now);
}

void PlVkLatency::present()
{ @autoreleasepool {
    // MoltenVK takes the drawable when the swapchain image is drawn to for the first time,
    // which waitToRender() does. So the last one belongs to the current image.
    id<CAMetalDrawable> drawable = [(DrawableSlot*)m_Slot take];
    trackPresentation(m_Tracker, m_Frame, nil, drawable);
    m_Frame = nullptr;
}}
