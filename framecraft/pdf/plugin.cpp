#include <QtQml/qqmlextensionplugin.h>
extern void qml_register_types_Framecraft_Pdf();
Q_GHS_KEEP_REFERENCE(qml_register_types_Framecraft_Pdf)
class FcPdfPlugin : public QQmlEngineExtensionPlugin {
    Q_OBJECT
    Q_PLUGIN_METADATA(IID QQmlEngineExtensionInterface_iid)
public:
    FcPdfPlugin(QObject *parent = nullptr) : QQmlEngineExtensionPlugin(parent) { volatile auto r = &qml_register_types_Framecraft_Pdf; Q_UNUSED(r) }
};
#include "plugin.moc"
