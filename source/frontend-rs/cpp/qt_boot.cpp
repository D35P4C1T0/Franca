// SPDX-License-Identifier: GPL-2.0-or-later

#include "qt_boot.h"

#include <QApplication>
#include <QCoreApplication>
#include <QDir>
#include <QEventLoop>
#include <QFileInfo>
#include <QIcon>
#include <QImage>
#include <QMetaObject>
#include <QPointer>
#include <QProgressDialog>
#include <QQmlApplicationEngine>
#include <QQmlContext>
#include <QQuickStyle>
#include <QQuickWindow>
#include <QThread>
#include <QTimer>
#include <QUrl>

namespace {

QQmlApplicationEngine* g_engine = nullptr;
QPointer<QProgressDialog> g_progress_dialog;
QString g_base_message;

bool on_gui_thread() {
    auto* app = QCoreApplication::instance();
    return app != nullptr && QThread::currentThread() == app->thread();
}

void set_ui_busy(bool busy) {
    if (g_engine != nullptr && g_engine->rootContext() != nullptr) {
        g_engine->rootContext()->setContextProperty(QStringLiteral("francaUiBusy"), busy);
    }
}

void close_progress_dialog() {
    if (g_progress_dialog) {
        g_progress_dialog->hide();
        g_progress_dialog->deleteLater();
        g_progress_dialog = nullptr;
    }
    g_base_message.clear();
    set_ui_busy(false);
}

} // namespace

extern "C" {

void franca_qt_set_cancelable_action(bool started,
                                     const char* message,
                                     void (*cancel_fn)(void*),
                                     void* cancel_ctx) {
    if (!on_gui_thread()) {
        return;
    }

    close_progress_dialog();

    if (!started) {
        return;
    }

    set_ui_busy(true);
    g_base_message = (message != nullptr && message[0] != '\0')
        ? QString::fromUtf8(message)
        : QStringLiteral("Working");

    auto* dlg = new QProgressDialog(
        g_base_message + QStringLiteral("…"),
        QObject::tr("Cancel"),
        0,
        0,
        nullptr);
    dlg->setWindowTitle(QStringLiteral("Franca"));
    dlg->setWindowModality(Qt::ApplicationModal);
    dlg->setWindowFlags(Qt::Dialog | Qt::WindowTitleHint | Qt::CustomizeWindowHint);
    dlg->setAutoClose(false);
    dlg->setAutoReset(false);
    dlg->setMinimumDuration(0);
    dlg->setMinimumWidth(340);

    QObject::connect(dlg, &QProgressDialog::canceled, dlg, [cancel_fn, cancel_ctx]() {
        if (cancel_fn != nullptr) {
            cancel_fn(cancel_ctx);
        }
    });

    g_progress_dialog = dlg;
    dlg->show();
    QCoreApplication::processEvents(QEventLoop::AllEvents, 20);
}

void franca_qt_update_cancelable_progress(int plugins_loaded) {
    if (!on_gui_thread() || !g_progress_dialog) {
        return;
    }

    if (plugins_loaded > 0) {
        const QString suffix = (plugins_loaded == 1)
            ? QStringLiteral(" (1 plugin loaded)")
            : QStringLiteral(" (%1 plugins loaded)").arg(plugins_loaded);
        g_progress_dialog->setLabelText(g_base_message + QStringLiteral("…") + suffix);
    }
    QCoreApplication::processEvents(QEventLoop::AllEvents, 20);
}

void franca_qt_process_events() {
    if (!on_gui_thread() || !g_progress_dialog) {
        return;
    }
    QCoreApplication::processEvents(QEventLoop::AllEvents, 20);
}

bool franca_qt_grab_window(const char* output_path, int* out_width, int* out_height) {
    if (!on_gui_thread() || g_engine == nullptr || output_path == nullptr || output_path[0] == '\0') {
        return false;
    }
    const auto roots = g_engine->rootObjects();
    if (roots.isEmpty()) {
        return false;
    }
    auto* win = qobject_cast<QQuickWindow*>(roots.first());
    if (win == nullptr) {
        return false;
    }
    QCoreApplication::processEvents(QEventLoop::AllEvents, 40);
    const QImage img = win->grabWindow();
    if (img.isNull()) {
        return false;
    }
    const QString path = QString::fromUtf8(output_path);
    const QDir dir = QFileInfo(path).dir();
    if (!dir.exists()) {
        dir.mkpath(QStringLiteral("."));
    }
    if (!img.save(path)) {
        return false;
    }
    if (out_width != nullptr) *out_width = img.width();
    if (out_height != nullptr) *out_height = img.height();
    return true;
}

bool franca_qt_get_window_size(int* out_width, int* out_height) {
    if (!on_gui_thread() || g_engine == nullptr) {
        return false;
    }
    const auto roots = g_engine->rootObjects();
    if (roots.isEmpty()) {
        return false;
    }
    auto* win = qobject_cast<QQuickWindow*>(roots.first());
    if (win == nullptr) {
        return false;
    }
    if (out_width != nullptr) *out_width = win->width();
    if (out_height != nullptr) *out_height = win->height();
    return true;
}

bool franca_qt_resize_window(int width, int height) {
    if (!on_gui_thread() || g_engine == nullptr || width < 320 || height < 240) {
        return false;
    }
    const auto roots = g_engine->rootObjects();
    if (roots.isEmpty()) {
        return false;
    }
    auto* win = qobject_cast<QQuickWindow*>(roots.first());
    if (win == nullptr) {
        return false;
    }
    win->resize(width, height);
    QCoreApplication::processEvents(QEventLoop::AllEvents, 40);
    return true;
}

} // extern "C"

namespace franca_qt {

int run_qt_app() {
    static char arg0[] = "franca";
    static char* argv[] = { arg0, nullptr };
    int argc = 1;

    // Prefer native KDE Breeze style (qqc2-desktop-style) unless overridden by user.
    if (qEnvironmentVariableIsEmpty("QT_QUICK_CONTROLS_STYLE")) {
        QQuickStyle::setStyle(QStringLiteral("org.kde.desktop"));
    }

    QApplication app(argc, argv);
    app.setApplicationName(QStringLiteral("Franca"));
    app.setApplicationDisplayName(QStringLiteral("Franca"));
    app.setOrganizationName(QStringLiteral("Franca"));
    app.setDesktopFileName(QStringLiteral("franca"));
    app.setWindowIcon(QIcon(QStringLiteral(":/franca.png")));

    QQmlApplicationEngine engine;
    g_engine = &engine;
    set_ui_busy(false);

    const QString qmlDir = qEnvironmentVariable("FRANCA_QML_DIR");
    const QUrl url = qmlDir.isEmpty()
        ? QUrl(QStringLiteral("qrc:/qt/qml/org/franca/app/qml/Main.qml"))
        : QUrl::fromLocalFile(QDir(qmlDir).filePath(QStringLiteral("Main.qml")));

    QObject::connect(
        &engine,
        &QQmlApplicationEngine::objectCreationFailed,
        &app,
        []() { QCoreApplication::exit(-1); },
        Qt::QueuedConnection);

    engine.load(url);
    if (engine.rootObjects().isEmpty()) {
        g_engine = nullptr;
        return -1;
    }

    const QString captureDir = qEnvironmentVariable("FRANCA_SCREENSHOT_DIR");
    if (!captureDir.isEmpty()) {
        if (auto* win = qobject_cast<QQuickWindow*>(engine.rootObjects().first())) {
            const QString suffix = qEnvironmentVariable("FRANCA_SCREENSHOT_SUFFIX");
            const QString tag = suffix.isEmpty() ? QString() : (QStringLiteral("-") + suffix);
            const int targetW = qEnvironmentVariableIntValue("FRANCA_SCREENSHOT_WIDTH");
            const int targetH = qEnvironmentVariableIntValue("FRANCA_SCREENSHOT_HEIGHT");
            if (targetW > 0 && targetH > 0) {
                win->resize(targetW, targetH);
            }
            QDir().mkpath(captureDir);

            QTimer::singleShot(1600, win, [win, captureDir, tag]() {
                const QImage rackImg = win->grabWindow();
                rackImg.save(QDir(captureDir).filePath(QStringLiteral("rack") + tag + QStringLiteral(".png")));

                QMetaObject::invokeMethod(win, "capturePreparePatchbay");

                QTimer::singleShot(1100, win, [win, captureDir, tag]() {
                    const QImage pbImg = win->grabWindow();
                    pbImg.save(QDir(captureDir).filePath(QStringLiteral("patchbay") + tag + QStringLiteral(".png")));
                    QMetaObject::invokeMethod(win, "captureQuit");
                });
            });
        }
    }

    const int rc = app.exec();
    close_progress_dialog();
    g_engine = nullptr;
    return rc;
}

} // namespace franca_qt
