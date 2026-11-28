import QtQuick

QtObject {
    required property var service
    property var _held: null

    function _sync(): void {
        if (_held === service)
            return;
        if (_held && typeof _held.refCount === "number")
            _held.refCount--;
        _held = service;
        if (_held && typeof _held.refCount === "number")
            _held.refCount++;
    }

    Component.onCompleted: _sync()
    onServiceChanged: _sync()
    Component.onDestruction: {
        if (_held && typeof _held.refCount === "number")
            _held.refCount--;
        _held = null;
    }
}
