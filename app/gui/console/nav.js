.pragma library

// Moves the focus between controls with the arrow keys or the D-pad

function focusables(item, list) {
    list = list || []
    for (var i = 0; i < item.children.length; i++) {
        var child = item.children[i]
        if (!child.visible || !child.enabled) {
            continue
        }
        if (child.activeFocusOnTab) {
            list.push(child)
        }
        else {
            focusables(child, list)
        }
    }
    return list
}

function focusFirst(container) {
    var items = focusables(container)
    if (items.length > 0) {
        items[0].forceActiveFocus(Qt.TabFocusReason)
    }
    return items.length > 0
}

// Returns false if there was nothing to move to
function step(container, direction) {
    var items = focusables(container)
    for (var i = 0; i < items.length; i++) {
        if (items[i].activeFocus) {
            var next = items[i + direction]
            if (next) {
                next.forceActiveFocus(Qt.TabFocusReason)
            }
            return !!next
        }
    }
    return focusFirst(container)
}
