import QtQuick 2.9
import QtQml 2.2
import QtQml.Models 2.2

import ComputerModel 1.0
import ComputerManager 1.0

// Splits the PCs into the ones that the user added and the ones that were just
// found on the network. Unlike in ComputerModel, items keep their identity when
// the list changes, so views can animate what changed.
Item {
    id: registry

    readonly property alias known: knownModel
    readonly property alias discovered: discoveredModel
    readonly property alias model: computerModel
    readonly property int knownCount: knownModel.count
    property var pcs: ({})
    property int revision: 0

    readonly property var fields: ["name", "online", "paired", "busy", "wakeable", "statusUnknown",
                                   "serverSupported", "details", "known"]

    visible: false

    function initialize() {
        computerModel.initialize(ComputerManager)
        tracker.model = computerModel
        sync()
    }

    // Returns the current state of a PC, or null if it was removed.
    // Bindings that use this must also read revision.
    function find(uuid) {
        return pcs[uuid] || null
    }

    function row(uuid) {
        var pc = find(uuid)
        return pc ? pc.row : -1
    }

    function first() {
        return knownModel.count > 0 ? pcs[knownModel.get(0).uuid] : null
    }

    function scheduleSync() {
        Qt.callLater(sync)
    }

    function sync() {
        var all = {}
        var lists = [[], []]
        for (var i = 0; i < tracker.count; i++) {
            var item = tracker.objectAt(i)
            if (!item || !item.pcUuid) {
                continue
            }
            var pc = { "uuid": item.pcUuid, "row": item.row }
            for (var f = 0; f < fields.length; f++) {
                pc[fields[f]] = item.values[f]
            }
            all[pc.uuid] = pc
            lists[pc.known ? 0 : 1].push(pc)
        }
        pcs = all
        apply(knownModel, lists[0])
        apply(discoveredModel, lists[1])
        revision++
    }

    function apply(target, list) {
        var i, j
        for (i = target.count - 1; i >= 0; i--) {
            var keep = false
            for (j = 0; j < list.length; j++) {
                keep = keep || list[j].uuid === target.get(i).uuid
            }
            if (!keep) {
                target.remove(i)
            }
        }

        for (i = 0; i < list.length; i++) {
            for (j = i; j < target.count && target.get(j).uuid !== list[i].uuid; j++) {}
            if (j >= target.count) {
                target.insert(i, list[i])
            }
            else {
                if (j !== i) {
                    target.move(j, i, 1)
                }
                target.set(i, list[i])
            }
        }
    }

    ComputerModel {
        id: computerModel
    }

    ListModel { id: knownModel }
    ListModel { id: discoveredModel }

    Instantiator {
        id: tracker
        asynchronous: false

        delegate: QtObject {
            readonly property int row: index
            readonly property string pcUuid: model.uuid || ""
            readonly property var values: [model.name, model.online, model.paired, model.busy, model.wakeable,
                                           model.statusUnknown, model.serverSupported, model.details, model.known]
            onValuesChanged: registry.scheduleSync()
            onRowChanged: registry.scheduleSync()
        }

        onObjectAdded: registry.scheduleSync()
        onObjectRemoved: registry.scheduleSync()
    }
}
