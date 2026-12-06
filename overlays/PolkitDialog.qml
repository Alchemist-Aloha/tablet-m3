import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Services.Polkit
import Quickshell.Wayland
import "../components"
import "../singletons"

Scope {
    id: root
    property bool enabled: true
    readonly property bool active: !!listener.item && listener.item.active
    readonly property bool registered: !!listener.item && listener.item.registered

    LazyLoader {
        id: listener
        active: root.enabled
        Scope {
            id: service
            readonly property var flow: agent.flow
            readonly property bool registered: agent.isRegistered
            readonly property bool wantsResponse: !!flow && flow.isResponseRequired && !flow.isCompleted
            readonly property bool active: !!flow && !flow.isCompleted && !flow.isCancelled && !ShellState.locked
            property bool showKeys: false

            function cancel(): void {
                credential.clear()
                if (flow && !flow.isCompleted && !flow.isCancelled) flow.cancelAuthenticationRequest()
            }

            function submit(): void {
                if (!active || !wantsResponse) return
                const request = flow
                const response = credential.text
                credential.clear()
                request.submit(response)
            }

            onFlowChanged: {
                credential.clear()
                showKeys = false
                if (ShellState.locked) cancel()
                else if (active) ShellState.hideOsk()
                localKeys.resetState()
            }
            onWantsResponseChanged: {
                credential.clear()
                if (active && wantsResponse) credential.forceActiveFocus()
            }

            PolkitAgent { id: agent }
            Connections {
                target: ShellState
                function onLockedChanged() { if (ShellState.locked) service.cancel() }
            }
            Connections {
                target: service.flow
                function onSelectedIdentityChanged() { credential.clear() }
                function onAuthenticationFailed() { credential.clear() }
            }

            Layer {
                id: dialog
                visible: service.active
                anchors { top: true; bottom: true; left: true; right: true }
                WlrLayershell.namespace: "tablet-m3-auth"
                WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive

                onVisibleChanged: {
                    if (visible) credential.forceActiveFocus()
                    else credential.clear()
                }

                Rectangle {
                    anchors.fill: parent
                    color: Theme.scrimFor(0.58)
                }

                FocusScope {
                    id: scene
                    anchors.fill: parent
                    focus: true
                    Keys.onEscapePressed: service.cancel()

                    Column {
                        readonly property int safeTop: 32
                        readonly property int safeBottom: 40
                        readonly property int keyboardBlockH: service.showKeys ? (localKeys.implicitHeight + 24 + 12) : 0
                        readonly property int maxCardH: Math.max(200, parent.height - safeTop - safeBottom - keyboardBlockH)
                        anchors.horizontalCenter: parent.horizontalCenter
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.verticalCenterOffset: Math.round((safeTop - safeBottom) / 2)
                        width: Math.min(784, parent.width - 48)
                        spacing: 12

                        Rectangle {
                            anchors.horizontalCenter: parent.horizontalCenter
                            width: Math.min(496, parent.width)
                            height: Math.min(parent.maxCardH, content.implicitHeight + 44)
                            radius: 28
                            color: Theme.surfaceContainerHigh
                            clip: true

                            Flickable {
                                anchors.fill: parent
                                anchors.margins: 22
                                contentWidth: width
                                contentHeight: content.implicitHeight
                                interactive: contentHeight > height + 2
                                boundsBehavior: Flickable.StopAtBounds
                                clip: true

                                ColumnLayout {
                                    id: content
                                    width: parent.width
                                    spacing: 12

                                M3Text {
                                    Layout.fillWidth: true
                                    text: "Authentication required"
                                    font.pixelSize: Theme.sp(24)
                                }
                                M3Text {
                                    Layout.fillWidth: true
                                    text: service.flow ? service.flow.message : ""
                                    textFormat: Text.PlainText
                                    wrapMode: Text.Wrap
                                    maximumLineCount: 4
                                    elide: Text.ElideRight
                                    font.pixelSize: Theme.sp(15)
                                    color: Theme.fgSurfaceVariant
                                }
                                Flow {
                                    Layout.fillWidth: true
                                    Layout.preferredHeight: implicitHeight
                                    visible: !!service.flow && service.flow.identities.length > 1
                                    spacing: 8

                                    Repeater {
                                        model: service.flow && service.flow.identities.length > 1 ? service.flow.identities : []
                                        delegate: M3Button {
                                            required property var modelData
                                            height: 48
                                            width: Math.min(implicitWidth, content.width)
                                            text: modelData.displayName
                                            selected: !!service.flow && service.flow.selectedIdentity === modelData
                                            enabled: service.active && service.wantsResponse
                                            onClicked: {
                                                credential.clear()
                                                service.flow.selectedIdentity = modelData
                                                credential.forceActiveFocus()
                                            }
                                        }
                                    }
                                }
                                M3Text {
                                    Layout.fillWidth: true
                                    visible: !!service.flow && service.flow.identities.length === 1
                                    text: service.flow && service.flow.selectedIdentity ? service.flow.selectedIdentity.displayName : ""
                                    textFormat: Text.PlainText
                                    elide: Text.ElideRight
                                    font.pixelSize: Theme.sp(15)
                                }
                                M3Field {
                                    id: credential
                                    Layout.fillWidth: true
                                    Layout.preferredHeight: 56
                                    placeholderText: service.flow && service.flow.inputPrompt ? service.flow.inputPrompt : "Password"
                                    Accessible.name: placeholderText
                                    echoMode: service.wantsResponse && service.flow.responseVisible ? TextInput.Normal : TextInput.Password
                                    passwordMaskDelay: 0
                                    inputMethodHints: Qt.ImhSensitiveData | Qt.ImhNoPredictiveText | Qt.ImhNoAutoUppercase
                                    readOnly: !service.active || !service.wantsResponse
                                    selectByMouse: false
                                    focus: true
                                    Keys.onPressed: event => {
                                        if (event.matches(StandardKey.Copy) || event.matches(StandardKey.Cut)
                                            || event.matches(StandardKey.Paste) || event.matches(StandardKey.Undo)
                                            || event.matches(StandardKey.Redo)) event.accepted = true
                                    }
                                    onAccepted: service.submit()
                                    onFieldTapped: {
                                        service.showKeys = true
                                        credential.forceActiveFocus()
                                    }
                                }
                                M3Text {
                                    Layout.fillWidth: true
                                    text: service.flow && service.flow.supplementaryMessage ? service.flow.supplementaryMessage
                                        : !service.wantsResponse ? "Waiting for authentication…"
                                        : service.flow && service.flow.failed ? "Authentication failed. Try again." : ""
                                    textFormat: Text.PlainText
                                    visible: text.length > 0
                                    wrapMode: Text.Wrap
                                    maximumLineCount: 3
                                    elide: Text.ElideRight
                                    font.pixelSize: Theme.sp(14)
                                    color: service.flow && (service.flow.supplementaryIsError || service.flow.failed) ? Theme.error : Theme.fgSurfaceVariant
                                }
                                RowLayout {
                                    Layout.alignment: Qt.AlignRight
                                    spacing: 8

                                    M3Button {
                                        Layout.preferredHeight: 48
                                        text: service.showKeys ? "Hide keys" : "Show keys"
                                        selected: service.showKeys
                                        onClicked: {
                                            service.showKeys = !service.showKeys
                                            credential.forceActiveFocus()
                                        }
                                    }
                                    M3Button {
                                        Layout.preferredHeight: 48
                                        text: "Cancel"
                                        onClicked: service.cancel()
                                    }
                                    M3Button {
                                        Layout.preferredHeight: 48
                                        text: "Authenticate"
                                        filled: true
                                        enabled: service.active && service.wantsResponse
                                        onClicked: {
                                            service.submit()
                                            if (service.active) credential.forceActiveFocus()
                                        }
                                    }
                                }
                                }
                            }
                        }

                        Rectangle {
                            width: parent.width
                            height: localKeys.implicitHeight + 24
                            radius: 28
                            color: Theme.surfaceContainer
                            visible: service.showKeys

                            TouchKeys {
                                id: localKeys
                                x: 12
                                y: 12
                                width: parent.width - 24
                                enabled: service.active && service.wantsResponse
                                onKeyPressed: (keysym, value) => {
                                    if (!enabled) return
                                    if (keysym === "Return") service.submit()
                                    else edit(credential, keysym, value)
                                    if (service.active) credential.forceActiveFocus()
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
