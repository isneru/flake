import QtQuick
import "root:/singletons"

Ribbons {
    ink: Theme.accent
    paper: Theme.bgDim
    full: Theme.fg
    hot: Theme.accent
    wrong: Theme.error
    morph: Motion.morph
    curve: Motion.curve
    fragmentShader: Motion.portalShader
}
