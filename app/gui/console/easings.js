.pragma library

// Curves for Motion.qml. QML gets all of them as Bezier splines, so that
// built-in curves and custom ones can be swapped while the app is running.

var names = ["Linear", "InQuad", "OutQuad", "InOutQuad", "InCubic", "OutCubic", "InOutCubic", "OutQuart",
             "InOutQuart", "OutExpo", "InOutSine", "Soft", "OutBack", "OutElastic", "OutBounce", "Custom"]

// Handles that look about the same as the curve, as x1, y1, x2, y2.
// A custom curve starts with these.
var handles = {
    "Linear": [0.33, 0.33, 0.67, 0.67],
    "InQuad": [0.33, 0, 0.67, 0.33],
    "OutQuad": [0.33, 0.67, 0.67, 1],
    "InOutQuad": [0.45, 0, 0.55, 1],
    "InCubic": [0.33, 0, 0.67, 0],
    "OutCubic": [0.33, 1, 0.67, 1],
    "InOutCubic": [0.65, 0, 0.35, 1],
    "OutQuart": [0.25, 1, 0.5, 1],
    "InOutQuart": [0.76, 0, 0.24, 1],
    "OutExpo": [0.16, 1, 0.3, 1],
    "InOutSine": [0.37, 0, 0.63, 1],
    "Soft": [0.22, 1, 0.36, 1],
    "OutBack": [0.34, 1.56, 0.64, 1],
    "OutElastic": [0.2, 1.4, 0.4, 1],
    "OutBounce": [0.3, 1, 0.6, 0.9]
}

function inOut(power) {
    return function(t) {
        return t < 0.5 ? Math.pow(2 * t, power) / 2 : 1 - Math.pow(2 - 2 * t, power) / 2
    }
}

function bounce(t) {
    var n = 7.5625
    if (t < 4 / 11) {
        return n * t * t
    }
    if (t < 8 / 11) {
        t -= 6 / 11
        return n * t * t + 0.75
    }
    if (t < 10 / 11) {
        t -= 9 / 11
        return n * t * t + 0.9375
    }
    t -= 21 / 22
    return n * t * t + 0.984375
}

var functions = {
    "Linear": function(t) { return t },
    "InQuad": function(t) { return t * t },
    "OutQuad": function(t) { return 1 - Math.pow(1 - t, 2) },
    "InOutQuad": inOut(2),
    "InCubic": function(t) { return t * t * t },
    "OutCubic": function(t) { return 1 - Math.pow(1 - t, 3) },
    "InOutCubic": inOut(3),
    "OutQuart": function(t) { return 1 - Math.pow(1 - t, 4) },
    "InOutQuart": inOut(4),
    "OutExpo": function(t) { return (1 - Math.pow(2, -10 * t)) / (1 - Math.pow(2, -10)) },
    "InOutSine": function(t) { return 0.5 - 0.5 * Math.cos(Math.PI * t) },
    "OutBack": function(t) { return 1 + 2.70158 * Math.pow(t - 1, 3) + 1.70158 * Math.pow(t - 1, 2) },
    "OutElastic": function(t) {
        return t <= 0 ? 0 : t >= 1 ? 1 : Math.pow(2, -10 * t) * Math.sin((t * 10 - 0.75) * 2 * Math.PI / 3) + 1
    },
    "OutBounce": bounce
}

// Where the pieces of a curve begin and end, and how many to use between those.
// More than 10 pieces in total overflow a buffer in Qt's QEasingCurve.
var stops = {
    "InOutQuad": [0, 0.5, 1],
    "InOutCubic": [0, 0.5, 1],
    "InOutQuart": [0, 0.5, 1],
    "OutBounce": [0, 4 / 11, 8 / 11, 10 / 11, 1],
    "OutElastic": [0, 0.059, 0.111, 0.177, 0.243, 0.319, 0.4, 0.514, 0.639, 0.784, 1]
}
var pieces = { "OutQuart": 8, "InOutQuart": 4, "OutExpo": 10, "InOutSine": 8 }

var cache = {}

// Control points in the format of easing.bezierCurve
function points(name, customHandles) {
    if (name === "Custom" || name === "Soft") {
        return (name === "Custom" && customHandles || handles.Soft).concat([1, 1])
    }
    if (!functions[name]) {
        name = "Linear"
    }
    if (cache[name]) {
        return cache[name]
    }

    var f = functions[name]
    var ends = stops[name] || [0, 1]
    var count = pieces[name] || 1
    var result = []
    for (var i = 0; i + 1 < ends.length; i++) {
        var h = (ends[i + 1] - ends[i]) / count
        for (var j = 0; j < count; j++) {
            // The cubic through four points of the curve
            var x = ends[i] + j * h
            var p0 = f(x), a = f(x + h / 3), b = f(x + 2 * h / 3), p3 = f(x + h)
            result.push(x + h / 3, (-5 * p0 + 18 * a - 9 * b + 2 * p3) / 6,
                        x + 2 * h / 3, (2 * p0 - 9 * a + 18 * b - 5 * p3) / 6,
                        x + h, p3)
        }
    }

    // Qt ignores curves that don't end exactly here
    result[result.length - 2] = 1
    result[result.length - 1] = 1
    cache[name] = result
    return result
}
