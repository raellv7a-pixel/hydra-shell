import QtQuick
import qs.Commons
import qs.Services.System
import qs.Services.UI
import "NotificationUtils.js" as NotifUtils

Item {
  id: center

  required property var panelRoot
  property bool compact: false

  readonly property bool motionActive: {
    const allowed = center.panelRoot ? center.panelRoot.motionAllowed : undefined;
    const base = allowed !== undefined ? Boolean(allowed) : Luminous.motion;
    return base && !center.panelRoot.dashboardPerformanceMode;
  }

  function normalizeAppName(value) {
    const name = String(value || "").trim();
    return name !== "" ? name : center.panelRoot.tr("unknownApp");
  }

  function groupRows() {
    const model = NotificationService.historyModel;
    const count = model ? model.count : 0;
    const groups = [];
    const groupsByKey = Object.create(null);
    const expandedKeys = NotificationService.expandedAppKeys;
    const lastSeen = Number(NotificationService.lastSeenTs || 0);

    for (let i = 0; i < count; i++) {
      const entry = model.get(i);
      if (!entry)
        continue;

      const appName = center.normalizeAppName(entry.appName);
      const appKey = NotificationService.notificationAppKey(entry);
      const isExpanded = Boolean(expandedKeys && Object.prototype.hasOwnProperty.call(expandedKeys, appKey) && expandedKeys[appKey]);
      const timestamp = NotifUtils.timestampMs(entry.timestamp);
      const recent = timestamp > lastSeen;
      const summary = String(entry.summary || "");
      const body = String(entry.body || "");

      let group = groupsByKey[appKey];
      if (!group) {
        group = {
          "appKey": appKey,
          "appName": appName,
          "appIcon": String(entry.appIcon || ""),
          "items": [],
          "expanded": isExpanded,
          "count": 0,
          "unreadCount": 0,
          "latestPreview": "",
          "latestTimestamp": 0,
          "hasLatest": false
        };
        groupsByKey[appKey] = group;
        groups.push(group);
      }

      if (!group.hasLatest) {
        group.hasLatest = true;
        group.latestPreview = NotifUtils.previewText(summary, body);
        group.latestTimestamp = timestamp;
      }

      group.count++;
      if (recent)
        group.unreadCount++;
      const entryIcon = String(entry.appIcon || "");
      if (!group.appIcon && entryIcon)
        group.appIcon = entryIcon;

      // Collapsed groups only need aggregate data; child details (including
      // avatar validation) are built only when the group is expanded.
      if (!group.expanded)
        continue;

      const notificationId = String(entry.id || "");
      const avatarImage = NotifUtils.safeImageSource(entry.avatarImage || "", ImageCacheService.notificationsDir) || NotifUtils.safeImageSource(entry.cachedImage || "", ImageCacheService.notificationsDir) || NotifUtils.safeImageSource(entry.originalImage || "", ImageCacheService.notificationsDir);
      group.items.push({
                         "notificationId": notificationId,
                         "appName": appName,
                         "appKey": appKey,
                         "summary": summary,
                         "body": body,
                         "timestamp": timestamp,
                         "urgency": Number(entry.urgency || 1),
                         "senderName": summary || appName,
                         "avatarImage": avatarImage,
                         "actionsJson": String(entry.actionsJson || "[]"),
                         "recent": recent
                       });
    }

    return groups;
  }

  // Keep delegates (and their scroll positions) when history updates in place.
  function syncRows(model, target, key) {
    const keep = new Set(target.map(row => row[key]));
    for (let i = model.count - 1; i >= 0; i--) {
      if (!keep.has(model.get(i)[key]))
        model.remove(i);
    }
    for (let i = 0; i < target.length; i++) {
      const want = target[i];
      let found = i;
      while (found < model.count && model.get(found)[key] !== want[key])
        found++;
      if (found === model.count) {
        model.insert(i, want);
        continue;
      }
      if (found !== i)
        model.move(found, i, 1);
      const current = model.get(i);
      for (const role in want) {
        if (role === "items")
          syncRows(current.items, want.items, "notificationId");
        else if (current[role] !== want[role])
          model.setProperty(i, role, want[role]);
      }
    }
  }

  function syncModel() {
    syncRows(rowsModel, center.groupRows(), "appKey");
  }

  ListModel { id: rowsModel }

  Connections {
    target: NotificationService.historyModel

    function onCountChanged() {
      center.syncModel();
    }
  }

  Connections {
    target: NotificationService

    function onHistoryEntryUpdated() {
      center.syncModel();
    }
    function onLastSeenTsChanged() {
      center.syncModel();
    }
    function onExpandedAppKeysChanged() {
      center.syncModel();
    }
  }

  Component.onCompleted: center.syncModel()

  ListView {
    id: listView

    anchors.fill: parent
    clip: true
    model: rowsModel
    spacing: Style.marginS
    boundsBehavior: Flickable.StopAtBounds
    flickableDirection: Flickable.VerticalFlick
    cacheBuffer: Math.round(320 * center.panelRoot.panelUnit)
    interactive: contentHeight > height
    pressDelay: 0
    reuseItems: false

    add: Transition {
      enabled: center.motionActive
      NumberAnimation {
        property: "opacity"
        from: 0
        to: 1
        duration: Style.animationFast
        easing.type: Easing.OutCubic
      }
    }

    move: Transition {
      enabled: center.motionActive
      NumberAnimation {
        property: "y"
        duration: Style.animationNormal
        easing.type: Easing.OutCubic
      }
    }

    displaced: Transition {
      enabled: center.motionActive
      NumberAnimation {
        property: "y"
        duration: Style.animationNormal
        easing.type: Easing.OutCubic
      }
    }

    remove: Transition {
      enabled: center.motionActive
      NumberAnimation {
        property: "opacity"
        to: 0
        duration: Style.animationFast
        easing.type: Easing.OutCubic
      }
    }

    populate: Transition {
      enabled: false
    }

    delegate: Rectangle {
      id: groupBox
      required property var model
      required property int index
      width: listView.width
      height: header.height + messages.height + (header.expanded ? Style.marginS : 0)
      radius: Style.radiusM
      color: header.expanded ? HydraColor.blend(center.panelRoot.m3SurfaceContainerLow, HydraColor.mPrimary, 0.06) : center.panelRoot.m3SurfaceContainerLow
      border.color: Qt.alpha(HydraColor.mPrimary, header.expanded ? 0.55 : 0.42)
      border.width: Style.borderS

      Behavior on color {
        enabled: center.motionActive
        ColorAnimation { duration: Style.animationFast }
      }

      NotificationGroupRow {
        id: header
        width: parent.width
        row: groupBox.model
        panelRoot: center.panelRoot
        compact: center.compact
        onExpandedChanged: if (expanded) Qt.callLater(groupBox.reveal)
      }

      function reveal() {
        if (index >= 0 && header.expanded)
          listView.positionViewAtIndex(index, ListView.Contain);
      }

      // Consume the entire wheel gesture, including overshoot at either end.
      // Otherwise the outer list starts scrolling the frame on the next tick.
      WheelHandler {
        target: null
        enabled: header.expanded && messages.interactive
        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
        onWheel: event => {
          const delta = event.pixelDelta.y || event.angleDelta.y / 120 * header.height;
          if (!delta)
            return;
          event.accepted = true;
          messages.cancelFlick();
          const offset = messages.contentY - messages.originY - delta;
          messages.contentY = messages.originY + Math.max(0, Math.min(offset, messages.contentHeight - messages.height));
        }
      }

      ListView {
        id: messages
        x: Style.marginXS
        y: header.height
        width: parent.width - 2 * x
        height: header.expanded ? Math.max(0, Math.min(contentHeight, listView.height - header.height - Style.marginS)) : 0
        visible: header.expanded
        model: groupBox.model.items
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        interactive: contentHeight > height
        flickableDirection: Flickable.VerticalFlick
        delegate: NotificationRow {
          required property var model
          width: messages.width
          panelRoot: center.panelRoot
          compact: center.compact
          row: model
        }
      }
    }
  }
}
