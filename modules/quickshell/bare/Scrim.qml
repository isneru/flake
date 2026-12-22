import QtQuick
import QtQuick.Effects
import "root:/singletons"

Item {
    id: root

    RectangularShadow {
        anchors.fill: parent
        radius: 110
        blur: 180
        spread: 20
        color: Theme.alpha(Theme.bgDim, 0.66)
    }

    RectangularShadow {
        anchors.fill: parent
        radius: 64
        blur: 70
        spread: 16
        color: Theme.alpha(Theme.bgDim, 0.88)
    }
}
