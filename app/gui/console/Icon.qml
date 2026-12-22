import QtQuick 2.9
import "."

Image {
    property string name
    property real size: 22 * Theme.u

    width: size
    height: size
    source: name ? Theme.icon(name) : ""
    sourceSize.width: Math.ceil(size)
    sourceSize.height: Math.ceil(size)
}
