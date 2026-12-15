// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint; Linux port of NotchSurfaceBackground.shade(openness:).
// Modified for the Efon Linux port: optional olive wash and an opaque solid mode (no sheen, no rim).
import QtQuick
import "VorssaintMotion.js" as Motion
import "IslandStyle.js" as Style

Rectangle {
    id: glass
    property bool highlighted: false
    property bool outlineEnabled: true
    property real glassOpenness: 0
    // Where the translucent part begins, from the top: 0 = the whole surface, 1 = none.
    property real glassStart: 0
    property bool washEnabled: false
    // solid: flat, fully opaque near-black body (Style.surfaceSolid) with no border, hairline or wash,
    // like the Vorssaint expanded island. Used by the closed pill and the opened island.
    property bool solid: false
    property real fillOpacity: 1.0
    radius: 28
    property real topCornerRadius: radius
    property real bottomCornerRadius: radius
    readonly property real clampedTopR: Math.max(0, Math.min(topCornerRadius, width / 2, height / 2))
    readonly property real clampedBottomR: Math.max(0, Math.min(bottomCornerRadius, width / 2, height / 2))
    topLeftRadius: clampedTopR
    topRightRadius: clampedTopR
    bottomLeftRadius: clampedBottomR
    bottomRightRadius: clampedBottomR
    color: "transparent"
    border.width: outlineEnabled && !solid ? 0.5 : 0
    border.color: highlighted ? Style.edgeHover : Style.edge
    // Solid body with four equal corners (the normal closed pill, banners): one plain Rectangle radius, drawn by
    // Qt's antialiased rounded-rect path every frame. The Canvas below (CPU raster, repainted a frame late and
    // stretched in between while the width springs) only draws the notch shape with square top corners; it was the
    // source of the soft, slightly bulging pill ends.
    readonly property bool uniformCorners: Math.abs(topCornerRadius - bottomCornerRadius) < 0.01
    Rectangle {
        objectName: "solidBody"
        visible: glass.solid
        anchors.fill: parent
        topLeftRadius: glass.clampedTopR
        topRightRadius: glass.clampedTopR
        bottomLeftRadius: glass.clampedBottomR
        bottomRightRadius: glass.clampedBottomR
        readonly property real clampedFillOpacity: Math.max(0, Math.min(1, glass.fillOpacity))
        color: Qt.rgba(0, 0, 0, clampedFillOpacity)
        border.width: clampedFillOpacity < 0.99 && glass.outlineEnabled ? 0.75 : 0
        border.color: Qt.rgba(1, 1, 1, 0.10 * (1 - clampedFillOpacity * 0.45))
        antialiasing: true
    }
    property Gradient glassGradient: Gradient {
        GradientStop { position: 0.00000000; color: Qt.rgba(0, 0, 0, Motion.glassShade(0.00000000, glass.glassOpenness, glass.glassStart)) }
        GradientStop { position: 0.01562500; color: Qt.rgba(0, 0, 0, Motion.glassShade(0.01562500, glass.glassOpenness, glass.glassStart)) }
        GradientStop { position: 0.03125000; color: Qt.rgba(0, 0, 0, Motion.glassShade(0.03125000, glass.glassOpenness, glass.glassStart)) }
        GradientStop { position: 0.04687500; color: Qt.rgba(0, 0, 0, Motion.glassShade(0.04687500, glass.glassOpenness, glass.glassStart)) }
        GradientStop { position: 0.06250000; color: Qt.rgba(0, 0, 0, Motion.glassShade(0.06250000, glass.glassOpenness, glass.glassStart)) }
        GradientStop { position: 0.07812500; color: Qt.rgba(0, 0, 0, Motion.glassShade(0.07812500, glass.glassOpenness, glass.glassStart)) }
        GradientStop { position: 0.09375000; color: Qt.rgba(0, 0, 0, Motion.glassShade(0.09375000, glass.glassOpenness, glass.glassStart)) }
        GradientStop { position: 0.10937500; color: Qt.rgba(0, 0, 0, Motion.glassShade(0.10937500, glass.glassOpenness, glass.glassStart)) }
        GradientStop { position: 0.12500000; color: Qt.rgba(0, 0, 0, Motion.glassShade(0.12500000, glass.glassOpenness, glass.glassStart)) }
        GradientStop { position: 0.14062500; color: Qt.rgba(0, 0, 0, Motion.glassShade(0.14062500, glass.glassOpenness, glass.glassStart)) }
        GradientStop { position: 0.15625000; color: Qt.rgba(0, 0, 0, Motion.glassShade(0.15625000, glass.glassOpenness, glass.glassStart)) }
        GradientStop { position: 0.17187500; color: Qt.rgba(0, 0, 0, Motion.glassShade(0.17187500, glass.glassOpenness, glass.glassStart)) }
        GradientStop { position: 0.18750000; color: Qt.rgba(0, 0, 0, Motion.glassShade(0.18750000, glass.glassOpenness, glass.glassStart)) }
        GradientStop { position: 0.20312500; color: Qt.rgba(0, 0, 0, Motion.glassShade(0.20312500, glass.glassOpenness, glass.glassStart)) }
        GradientStop { position: 0.21875000; color: Qt.rgba(0, 0, 0, Motion.glassShade(0.21875000, glass.glassOpenness, glass.glassStart)) }
        GradientStop { position: 0.23437500; color: Qt.rgba(0, 0, 0, Motion.glassShade(0.23437500, glass.glassOpenness, glass.glassStart)) }
        GradientStop { position: 0.25000000; color: Qt.rgba(0, 0, 0, Motion.glassShade(0.25000000, glass.glassOpenness, glass.glassStart)) }
        GradientStop { position: 0.26562500; color: Qt.rgba(0, 0, 0, Motion.glassShade(0.26562500, glass.glassOpenness, glass.glassStart)) }
        GradientStop { position: 0.28125000; color: Qt.rgba(0, 0, 0, Motion.glassShade(0.28125000, glass.glassOpenness, glass.glassStart)) }
        GradientStop { position: 0.29687500; color: Qt.rgba(0, 0, 0, Motion.glassShade(0.29687500, glass.glassOpenness, glass.glassStart)) }
        GradientStop { position: 0.31250000; color: Qt.rgba(0, 0, 0, Motion.glassShade(0.31250000, glass.glassOpenness, glass.glassStart)) }
        GradientStop { position: 0.32812500; color: Qt.rgba(0, 0, 0, Motion.glassShade(0.32812500, glass.glassOpenness, glass.glassStart)) }
        GradientStop { position: 0.34375000; color: Qt.rgba(0, 0, 0, Motion.glassShade(0.34375000, glass.glassOpenness, glass.glassStart)) }
        GradientStop { position: 0.35937500; color: Qt.rgba(0, 0, 0, Motion.glassShade(0.35937500, glass.glassOpenness, glass.glassStart)) }
        GradientStop { position: 0.37500000; color: Qt.rgba(0, 0, 0, Motion.glassShade(0.37500000, glass.glassOpenness, glass.glassStart)) }
        GradientStop { position: 0.39062500; color: Qt.rgba(0, 0, 0, Motion.glassShade(0.39062500, glass.glassOpenness, glass.glassStart)) }
        GradientStop { position: 0.40625000; color: Qt.rgba(0, 0, 0, Motion.glassShade(0.40625000, glass.glassOpenness, glass.glassStart)) }
        GradientStop { position: 0.42187500; color: Qt.rgba(0, 0, 0, Motion.glassShade(0.42187500, glass.glassOpenness, glass.glassStart)) }
        GradientStop { position: 0.43750000; color: Qt.rgba(0, 0, 0, Motion.glassShade(0.43750000, glass.glassOpenness, glass.glassStart)) }
        GradientStop { position: 0.45312500; color: Qt.rgba(0, 0, 0, Motion.glassShade(0.45312500, glass.glassOpenness, glass.glassStart)) }
        GradientStop { position: 0.46875000; color: Qt.rgba(0, 0, 0, Motion.glassShade(0.46875000, glass.glassOpenness, glass.glassStart)) }
        GradientStop { position: 0.48437500; color: Qt.rgba(0, 0, 0, Motion.glassShade(0.48437500, glass.glassOpenness, glass.glassStart)) }
        GradientStop { position: 0.50000000; color: Qt.rgba(0, 0, 0, Motion.glassShade(0.50000000, glass.glassOpenness, glass.glassStart)) }
        GradientStop { position: 0.51562500; color: Qt.rgba(0, 0, 0, Motion.glassShade(0.51562500, glass.glassOpenness, glass.glassStart)) }
        GradientStop { position: 0.53125000; color: Qt.rgba(0, 0, 0, Motion.glassShade(0.53125000, glass.glassOpenness, glass.glassStart)) }
        GradientStop { position: 0.54687500; color: Qt.rgba(0, 0, 0, Motion.glassShade(0.54687500, glass.glassOpenness, glass.glassStart)) }
        GradientStop { position: 0.56250000; color: Qt.rgba(0, 0, 0, Motion.glassShade(0.56250000, glass.glassOpenness, glass.glassStart)) }
        GradientStop { position: 0.57812500; color: Qt.rgba(0, 0, 0, Motion.glassShade(0.57812500, glass.glassOpenness, glass.glassStart)) }
        GradientStop { position: 0.59375000; color: Qt.rgba(0, 0, 0, Motion.glassShade(0.59375000, glass.glassOpenness, glass.glassStart)) }
        GradientStop { position: 0.60937500; color: Qt.rgba(0, 0, 0, Motion.glassShade(0.60937500, glass.glassOpenness, glass.glassStart)) }
        GradientStop { position: 0.62500000; color: Qt.rgba(0, 0, 0, Motion.glassShade(0.62500000, glass.glassOpenness, glass.glassStart)) }
        GradientStop { position: 0.64062500; color: Qt.rgba(0, 0, 0, Motion.glassShade(0.64062500, glass.glassOpenness, glass.glassStart)) }
        GradientStop { position: 0.65625000; color: Qt.rgba(0, 0, 0, Motion.glassShade(0.65625000, glass.glassOpenness, glass.glassStart)) }
        GradientStop { position: 0.67187500; color: Qt.rgba(0, 0, 0, Motion.glassShade(0.67187500, glass.glassOpenness, glass.glassStart)) }
        GradientStop { position: 0.68750000; color: Qt.rgba(0, 0, 0, Motion.glassShade(0.68750000, glass.glassOpenness, glass.glassStart)) }
        GradientStop { position: 0.70312500; color: Qt.rgba(0, 0, 0, Motion.glassShade(0.70312500, glass.glassOpenness, glass.glassStart)) }
        GradientStop { position: 0.71875000; color: Qt.rgba(0, 0, 0, Motion.glassShade(0.71875000, glass.glassOpenness, glass.glassStart)) }
        GradientStop { position: 0.73437500; color: Qt.rgba(0, 0, 0, Motion.glassShade(0.73437500, glass.glassOpenness, glass.glassStart)) }
        GradientStop { position: 0.75000000; color: Qt.rgba(0, 0, 0, Motion.glassShade(0.75000000, glass.glassOpenness, glass.glassStart)) }
        GradientStop { position: 0.76562500; color: Qt.rgba(0, 0, 0, Motion.glassShade(0.76562500, glass.glassOpenness, glass.glassStart)) }
        GradientStop { position: 0.78125000; color: Qt.rgba(0, 0, 0, Motion.glassShade(0.78125000, glass.glassOpenness, glass.glassStart)) }
        GradientStop { position: 0.79687500; color: Qt.rgba(0, 0, 0, Motion.glassShade(0.79687500, glass.glassOpenness, glass.glassStart)) }
        GradientStop { position: 0.81250000; color: Qt.rgba(0, 0, 0, Motion.glassShade(0.81250000, glass.glassOpenness, glass.glassStart)) }
        GradientStop { position: 0.82812500; color: Qt.rgba(0, 0, 0, Motion.glassShade(0.82812500, glass.glassOpenness, glass.glassStart)) }
        GradientStop { position: 0.84375000; color: Qt.rgba(0, 0, 0, Motion.glassShade(0.84375000, glass.glassOpenness, glass.glassStart)) }
        GradientStop { position: 0.85937500; color: Qt.rgba(0, 0, 0, Motion.glassShade(0.85937500, glass.glassOpenness, glass.glassStart)) }
        GradientStop { position: 0.87500000; color: Qt.rgba(0, 0, 0, Motion.glassShade(0.87500000, glass.glassOpenness, glass.glassStart)) }
        GradientStop { position: 0.89062500; color: Qt.rgba(0, 0, 0, Motion.glassShade(0.89062500, glass.glassOpenness, glass.glassStart)) }
        GradientStop { position: 0.90625000; color: Qt.rgba(0, 0, 0, Motion.glassShade(0.90625000, glass.glassOpenness, glass.glassStart)) }
        GradientStop { position: 0.92187500; color: Qt.rgba(0, 0, 0, Motion.glassShade(0.92187500, glass.glassOpenness, glass.glassStart)) }
        GradientStop { position: 0.93750000; color: Qt.rgba(0, 0, 0, Motion.glassShade(0.93750000, glass.glassOpenness, glass.glassStart)) }
        GradientStop { position: 0.95312500; color: Qt.rgba(0, 0, 0, Motion.glassShade(0.95312500, glass.glassOpenness, glass.glassStart)) }
        GradientStop { position: 0.96875000; color: Qt.rgba(0, 0, 0, Motion.glassShade(0.96875000, glass.glassOpenness, glass.glassStart)) }
        GradientStop { position: 0.98437500; color: Qt.rgba(0, 0, 0, Motion.glassShade(0.98437500, glass.glassOpenness, glass.glassStart)) }
        GradientStop { position: 1.00000000; color: Qt.rgba(0, 0, 0, Motion.glassShade(1.00000000, glass.glassOpenness, glass.glassStart)) }
    }
    gradient: solid ? null : glassGradient
    // Doom palette: olive-black wash over the gradient (opt-in, so other callers keep plain glass).
    Rectangle {
        visible: glass.washEnabled && !glass.solid
        anchors.fill: parent; anchors.margins: glass.border.width
        topLeftRadius: Math.max(0, glass.clampedTopR - glass.border.width)
        topRightRadius: Math.max(0, glass.clampedTopR - glass.border.width)
        bottomLeftRadius: Math.max(0, glass.clampedBottomR - glass.border.width)
        bottomRightRadius: Math.max(0, glass.clampedBottomR - glass.border.width)
        color: Style.surfaceWash; opacity: Style.surfaceWashOpacity
    }
    Rectangle {
        visible: glass.outlineEnabled && !glass.solid
        x: parent.clampedTopR; y: 0; width: Math.max(0, parent.width - parent.clampedTopR * 2); height: 0.5
        color: Qt.rgba(1, 1, 1, 0.09 + glass.glassOpenness * 0.16)
    }
}
