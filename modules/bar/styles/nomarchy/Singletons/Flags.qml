pragma Singleton
import QtQuick
import qs.services as SunbirdServices

QtObject {
    id: root
    property bool dnd: SunbirdServices.Notifications.doNotDisturb ?? false
}
