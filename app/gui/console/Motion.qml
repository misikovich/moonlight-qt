pragma Singleton
import QtQuick 2.9

import MotionStore 1.0

import "easings.js" as Easings

// Every animation of the UI, with its duration in ms and its curve. Use them like this:
//     duration: Motion.ms.ring; easing.bezierCurve: Motion.curve.ring
// MotionPanel (Ctrl+Shift+M) changes them while the app is running, and StreamTuner (the
// same keys in the Quick Menu) those of the stream. Only dev builds have them. To make a
// change permanent, copy it from the panel and change the defaults here.
QtObject {
    id: motion

    // Tokens without a curve are delays or have a fixed one. Those with loop repeat forever,
    // and those with styled are skipped if the style of the group is "none".
    readonly property var groups: [
        {
            "id": "pages", "name": "Pages", "replay": true,
            "style": "zoom", "styles": ["fade", "slide", "zoom", "none"],
            "tokens": [
                { "id": "pageOut", "name": "Old page leaves", "ms": 430, "curve": "OutQuart", "styled": true },
                { "id": "pageDelay", "name": "Wait before the new page", "ms": 80, "styled": true },
                { "id": "pageIn", "name": "New page appears", "ms": 570, "curve": "OutQuart", "styled": true },
                { "id": "topBar", "name": "Top bar fade", "ms": 240, "curve": "InOutQuad" },
                { "id": "topBarSwap", "name": "Title turns into PC name", "ms": 420, "curve": "Linear" }
            ]
        },
        {
            "id": "covers", "name": "PCs and games", "replay": true,
            "style": "rise", "styles": ["rise", "drop", "slide", "zoom", "fade", "none"],
            "tokens": [
                { "id": "cardMove", "name": "PC arrives", "ms": 620, "curve": "OutQuart", "styled": true },
                { "id": "cardFade", "name": "PC fade", "ms": 300, "curve": "Linear", "styled": true },
                { "id": "cardDelay", "name": "Wait before the first PC", "ms": 80, "styled": true },
                { "id": "cardStagger", "name": "Wait between PCs", "ms": 60, "styled": true },
                { "id": "tileMove", "name": "Game arrives", "ms": 580, "curve": "OutQuart", "styled": true },
                { "id": "tileFade", "name": "Game fade", "ms": 260, "curve": "Linear", "styled": true },
                { "id": "tileDelay", "name": "Wait before the first game", "ms": 40, "styled": true },
                { "id": "tileStagger", "name": "Wait between games", "ms": 45, "styled": true },
                { "id": "ring", "name": "Selection ring moves", "ms": 420, "curve": "OutQuart" },
                { "id": "ringFade", "name": "Selection ring fade", "ms": 260, "curve": "Linear" },
                { "id": "ringDelay", "name": "Wait before the ring", "ms": 320 },
                { "id": "shelfScroll", "name": "Shelf scrolls", "ms": 520, "curve": "Soft" },
                { "id": "cardColor", "name": "PC color", "ms": 220, "curve": "Linear" },
                { "id": "coverFade", "name": "Cover loads", "ms": 260, "curve": "Linear" },
                { "id": "nameIn", "name": "Game name appears", "ms": 220, "curve": "InQuad" },
                { "id": "nameOut", "name": "Game name leaves", "ms": 90, "curve": "OutQuad" },
                { "id": "offlineDim", "name": "Shelf dims when offline", "ms": 400, "curve": "Linear" },
                { "id": "offlineText", "name": "Offline message", "ms": 300, "curve": "Linear" },
                { "id": "searchPulse", "name": "Looking for a PC", "ms": 620, "curve": "InOutSine", "loop": true }
            ]
        },
        {
            "id": "background", "name": "Background",
            "tokens": [
                { "id": "backdropColors", "name": "Colors follow the game", "ms": 1420 },
                { "id": "backdropGlow", "name": "Glow fade", "ms": 700, "curve": "InOutQuad" },
                { "id": "backdropDim", "name": "Dims for settings", "ms": 1300, "curve": "OutQuart" }
            ]
        },
        {
            "id": "panel", "name": "PC menu", "replay": true,
            "style": "grow", "styles": ["grow", "shrink", "fade", "none"],
            "tokens": [
                { "id": "panelIn", "name": "Opens", "ms": 380, "curve": "OutQuart", "styled": true },
                { "id": "panelFadeIn", "name": "Opening fade", "ms": 140, "curve": "Linear", "styled": true },
                { "id": "panelOut", "name": "Closes", "ms": 150, "curve": "InQuad", "styled": true },
                { "id": "panelFadeOut", "name": "Closing fade", "ms": 150, "curve": "Linear", "styled": true },
                { "id": "panelShade", "name": "Darkens the rest", "ms": 260, "curve": "Linear" },
                { "id": "panelSize", "name": "Changes size", "ms": 440, "curve": "OutQuart" },
                { "id": "panelPage", "name": "Page slides", "ms": 440, "curve": "Soft" },
                { "id": "panelPageFade", "name": "Page fade", "ms": 220, "curve": "Linear" },
                { "id": "panelListFade", "name": "PC list fade", "ms": 180, "curve": "Linear" },
                { "id": "panelArrow", "name": "Arrow in the top bar", "ms": 420, "curve": "OutQuart" },
                { "id": "addressShake", "name": "Wrong address shake", "ms": 340 },
                { "id": "pinIn", "name": "PIN digit appears", "ms": 460, "curve": "OutQuart" },
                { "id": "pinFade", "name": "PIN digit fade", "ms": 160, "curve": "Linear" },
                { "id": "pinStagger", "name": "Wait between digits", "ms": 60 },
                { "id": "pinColor", "name": "PIN digit color", "ms": 260, "curve": "Linear" },
                { "id": "pinJump", "name": "Paired: digit jumps", "ms": 150, "curve": "OutQuad" },
                { "id": "pinLand", "name": "Paired: digit lands", "ms": 320, "curve": "InOutQuad" },
                { "id": "pinPulse", "name": "Waiting for the PC", "ms": 700, "curve": "InOutSine", "loop": true }
            ]
        },
        {
            "id": "dialogs", "name": "Dialogs and notes", "replay": true,
            "style": "grow", "styles": ["grow", "shrink", "fade", "none"],
            "tokens": [
                { "id": "dialogIn", "name": "Opens", "ms": 360, "curve": "OutQuart", "styled": true },
                { "id": "dialogFadeIn", "name": "Opening fade", "ms": 140, "curve": "Linear", "styled": true },
                { "id": "dialogOut", "name": "Closes", "ms": 140, "curve": "Linear", "styled": true },
                { "id": "dialogFadeOut", "name": "Closing fade", "ms": 140, "curve": "Linear", "styled": true },
                { "id": "dialogShade", "name": "Darkens the rest", "ms": 220, "curve": "Linear" },
                { "id": "dialogButton", "name": "Button color", "ms": 140, "curve": "Linear" },
                { "id": "toast", "name": "Note fade", "ms": 240, "curve": "InOutQuad" }
            ]
        },
        {
            "id": "settings", "name": "Settings", "replay": true,
            "style": "vertical", "styles": ["vertical", "horizontal", "fade", "none"],
            "tokens": [
                { "id": "categoryOut", "name": "Old category leaves", "ms": 100, "curve": "InQuad", "styled": true },
                { "id": "categoryFadeOut", "name": "Old category fade", "ms": 100, "curve": "Linear", "styled": true },
                { "id": "categoryIn", "name": "New category arrives", "ms": 320, "curve": "OutQuart", "styled": true },
                { "id": "categoryFadeIn", "name": "New category fade", "ms": 220, "curve": "Linear", "styled": true },
                { "id": "categoryMark", "name": "Category highlight moves", "ms": 320, "curve": "OutQuart" },
                { "id": "categoryColor", "name": "Category text color", "ms": 200, "curve": "Linear" },
                { "id": "settingsScroll", "name": "Scrolls to a row", "ms": 380, "curve": "Soft" },
                { "id": "expand", "name": "Row unfolds", "ms": 380, "curve": "OutQuart" },
                { "id": "expandFade", "name": "Options fade", "ms": 180, "curve": "Linear" },
                { "id": "helpOut", "name": "Old help text leaves", "ms": 80, "curve": "Linear" },
                { "id": "helpIn", "name": "New help text appears", "ms": 180, "curve": "Linear" }
            ]
        },
        {
            "id": "controls", "name": "Buttons and switches",
            "tokens": [
                { "id": "press", "name": "Press", "ms": 320, "curve": "OutQuart" },
                { "id": "hover", "name": "Hover and focus", "ms": 160, "curve": "Linear" },
                { "id": "toggle", "name": "Switch moves", "ms": 420, "curve": "OutQuart" },
                { "id": "toggleStretch", "name": "Switch stretches", "ms": 180, "curve": "OutQuad" },
                { "id": "toggleColor", "name": "Switch color", "ms": 220, "curve": "Linear" },
                { "id": "segment", "name": "Option highlight moves", "ms": 320, "curve": "OutQuart" },
                { "id": "segmentColor", "name": "Option text color", "ms": 200, "curve": "Linear" }
            ]
        },
        {
            "id": "start", "name": "App start and loading",
            "tokens": [
                { "id": "logoIn", "name": "Logo appears", "ms": 450, "curve": "InOutQuad" },
                { "id": "logoHold", "name": "Logo stays", "ms": 350 },
                { "id": "logoOut", "name": "Logo leaves", "ms": 350, "curve": "InOutQuad" },
                { "id": "bootOut", "name": "Home screen appears", "ms": 400, "curve": "InOutQuad" },
                { "id": "loadingGlow", "name": "Loading glow fade", "ms": 300, "curve": "InOutQuad" },
                { "id": "loadingFade", "name": "Loading bar fade", "ms": 260, "curve": "InOutQuad" },
                { "id": "loadingBar", "name": "Loading bar travels", "ms": 900, "curve": "InOutSine", "loop": true },
                // People wait about 2 s before they wonder what is going on (Miller 1968, Nah 2004),
                // and notice a wait after 1 s (Nielsen)
                { "id": "loadingTextDelay", "name": "Wait before the stream status text", "ms": 2000 },
                { "id": "loadingTextHold", "name": "Wait before the next stream status", "ms": 1000 },
                { "id": "loadingTextOut", "name": "Old status text leaves", "ms": 90, "curve": "Linear" },
                { "id": "loadingTextIn", "name": "New status text appears", "ms": 180, "curve": "Linear" }
            ]
        },
        {
            // The defaults of all but curtainOut are repeated in app/streaming/
            "id": "stream", "name": "Stream and Quick Menu",
            "tokens": [
                { "id": "curtainIn", "name": "App fades to black", "ms": 200, "curve": "InOutQuad" },
                { "id": "curtainOut", "name": "App returns from black", "ms": 380, "curve": "InOutQuad" },
                { "id": "menuIn", "name": "Quick Menu opens", "ms": 500, "curve": "OutQuart" },
                { "id": "menuOut", "name": "Quick Menu closes", "ms": 500, "curve": "OutQuart" },
                { "id": "streamIn", "name": "Stream appears", "ms": 420, "curve": "InOutSine" },
                { "id": "streamOut", "name": "Stream leaves", "ms": 260, "curve": "InOutSine" },
                { "id": "windowFade", "name": "Window crossfade (macOS)", "ms": 260, "curve": "Linear" }
            ]
        }
    ]

    readonly property var state: MotionStore.state
    readonly property var changes: state.tokens || {}
    readonly property real speed: state.speed || 1
    readonly property bool changed: Object.keys(state).length > 0

    // Qt is suspended during a stream, so StreamTuner changes the animations there
    Component.onCompleted: {
        if (!MotionStore.toolsEnabled) {
            return
        }
        var stream = groups.filter(function(group) { return group.id === "stream" })[0]
        var curves = Easings.names.filter(function(name) { return name !== "Custom" })
        MotionStore.describe(stream.tokens, curves.map(function(name) {
            return { "name": name, "points": Easings.points(name) }
        }))
    }

    // Changes to play the entrance of the PCs and games again
    property int replayCount: 0

    // What the animations use, by token
    readonly property var ms: {
        var result = {}
        groups.forEach(function(group) {
            var off = motion.styleOf(group) === "none"
            group.tokens.forEach(function(token) {
                var value = off && token.styled ? 0 : motion.msOf(token)
                // Endless animations without any duration would hang
                result[token.id] = Math.round(Math.max(token.loop ? 50 : 0, value) / motion.speed)
            })
        })
        return result
    }
    readonly property var curve: {
        var result = {}
        groups.forEach(function(group) {
            group.tokens.forEach(function(token) {
                if (token.curve) {
                    result[token.id] = Easings.points(motion.curveOf(token), motion.handlesOf(token))
                }
            })
        })
        return result
    }
    readonly property var style: {
        var result = {}
        groups.forEach(function(group) {
            if (group.style) {
                result[group.id] = motion.styleOf(group)
            }
        })
        return result
    }

    // Where PCs and games come from, in design units, and how much smaller they are
    readonly property real entranceX: style.covers === "slide" ? 1 : 0
    readonly property real entranceY: style.covers === "rise" ? 1 : style.covers === "drop" ? -1 : 0
    readonly property real entranceShrink: style.covers === "zoom" ? 0.3 : 0

    // Scale of a popup before it opens and after it closes
    function popupScale(style, normal) {
        return style === "grow" ? normal : style === "shrink" ? 2 - normal : 1
    }

    // Settings of a token or group, without the speed

    function msOf(token) {
        var change = changes[token.id]
        return change && change.ms !== undefined ? change.ms : token.ms
    }

    function curveOf(token) {
        var change = changes[token.id]
        return change && change.curve || token.curve || ""
    }

    function handlesOf(token) {
        var change = changes[token.id]
        return change && change.handles || Easings.handles[curveOf(token)] || Easings.handles.Soft
    }

    function styleOf(group) {
        return state.styles && state.styles[group.id] || group.style || ""
    }

    // Changes from the motion panel

    function edit(change) {
        var next = JSON.parse(JSON.stringify(state))
        next.tokens = next.tokens || {}
        next.styles = next.styles || {}
        change(next)
        if (Object.keys(next.tokens).length === 0) {
            delete next.tokens
        }
        if (Object.keys(next.styles).length === 0) {
            delete next.styles
        }
        MotionStore.state = next
    }

    function setSpeed(value) {
        edit(function(next) {
            next.speed = value
            if (value === 1) {
                delete next.speed
            }
        })
    }

    function setStyle(group, value) {
        edit(function(next) {
            next.styles[group.id] = value
            if (value === group.style) {
                delete next.styles[group.id]
            }
        })
    }

    function setMs(token, value) {
        edit(function(next) {
            var change = next.tokens[token.id] || {}
            change.ms = Math.max(token.loop ? 50 : 0, Math.round(value))
            if (change.ms === token.ms) {
                delete change.ms
            }
            next.tokens[token.id] = change
            if (Object.keys(change).length === 0) {
                delete next.tokens[token.id]
            }
        })
    }

    function setCurve(token, name, handles) {
        edit(function(next) {
            var change = next.tokens[token.id] || {}
            delete change.curve
            delete change.handles
            delete change.points
            if (name !== token.curve) {
                change.curve = name
                // The C++ side can't work these out itself
                change.points = Easings.points(name, handles)
                if (name === "Custom") {
                    change.handles = handles
                }
            }
            next.tokens[token.id] = change
            if (Object.keys(change).length === 0) {
                delete next.tokens[token.id]
            }
        })
    }

    function reset(token) {
        edit(function(next) { delete next.tokens[token.id] })
    }

    function resetAll() {
        MotionStore.state = {}
    }

    // Everything that differs from the defaults, as text
    function copyChanges() {
        var lines = []
        if (speed !== 1) {
            lines.push("speed: " + speed + "x")
        }
        groups.forEach(function(group) {
            if (motion.styleOf(group) !== (group.style || "")) {
                lines.push(group.id + " style: " + group.style + " -> " + motion.styleOf(group))
            }
            group.tokens.forEach(function(token) {
                if (!motion.changes[token.id]) {
                    return
                }
                var parts = []
                if (motion.msOf(token) !== token.ms) {
                    parts.push(token.ms + " -> " + motion.msOf(token) + " ms")
                }
                if (motion.curveOf(token) !== (token.curve || "")) {
                    parts.push(token.curve + " -> " + motion.curveOf(token) +
                               (motion.curveOf(token) === "Custom" ? " [" + motion.handlesOf(token).join(", ") + "]" : ""))
                }
                lines.push(token.id + ": " + parts.join(", "))
            })
        })
        MotionStore.copy(lines.join("\n") + "\n")
    }
}
