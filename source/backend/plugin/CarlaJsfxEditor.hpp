// SPDX-License-Identifier: GPL-2.0-or-later
#pragma once

#include <QApplication>
#include <QKeyEvent>
#include <QMenu>
#include <QPainter>
#include <QScreen>
#include <QScrollArea>
#include <QScrollBar>
#include <QTimer>

class CarlaJsfxEditor final : public QWidget
{
    ysfx_u effect;
    QImage frame;
    QTimer timer;
    bool drawing = false;

    static uint32_t modifiers(Qt::KeyboardModifiers mods)
    {
        return (mods.testFlag(Qt::ShiftModifier) ? ysfx_mod_shift : 0)
             | (mods.testFlag(Qt::ControlModifier) ? ysfx_mod_ctrl : 0)
             | (mods.testFlag(Qt::AltModifier) ? ysfx_mod_alt : 0)
             | (mods.testFlag(Qt::MetaModifier) ? ysfx_mod_super : 0);
    }

    static int32_t showMenu(void* data, const char* text, int32_t x, int32_t y)
    {
        ysfx_menu_u spec(ysfx_parse_menu(text));
        if (!spec)
            return 0;
        auto* const canvas = static_cast<CarlaJsfxEditor*>(data);
        QMenu menu(canvas);
        QMenu* current = &menu;
        for (uint32_t i = 0; i < spec->insn_count; ++i)
        {
            const auto& item = spec->insns[i];
            if (item.opcode == ysfx_menu_separator)
                current->addSeparator();
            else if (item.opcode == ysfx_menu_endsub)
            {
                if (current != &menu)
                    current = static_cast<QMenu*>(current->parentWidget());
            }
            else
            {
                const QString name = QString::fromUtf8(item.name).replace("&", "&&");
                QAction* action;
                if (item.opcode == ysfx_menu_sub)
                {
                    current = current->addMenu(name);
                    action = current->menuAction();
                }
                else
                {
                    action = current->addAction(name);
                    action->setData(item.id);
                }
                action->setEnabled(!(item.item_flags & ysfx_menu_item_disabled));
                if (item.item_flags & ysfx_menu_item_checked)
                {
                    action->setCheckable(true);
                    action->setChecked(true);
                }
            }
        }
        const QAction* const chosen = menu.exec(canvas->mapToGlobal(QPoint(x, y)));
        return chosen ? chosen->data().toInt() : 0;
    }

    void draw()
    {
        // gfx_showmenu runs a nested Qt event loop while ysfx holds the graphics lock.
        if (drawing || !isVisible())
            return;
        if (frame.size() != size())
        {
            frame = QImage(size(), QImage::Format_RGB32);
            if (frame.isNull())
                return;
            frame.fill(Qt::black);
            ysfx_gfx_config_t config{};
            config.pixel_width = width();
            config.pixel_height = height();
            config.pixels = frame.bits();
            config.scale_factor = 1;
            config.user_data = this;
            config.show_menu = showMenu;
            ysfx_gfx_setup(effect.get(), &config);
        }
        drawing = true;
        if (ysfx_gfx_run(effect.get()))
            update();
        drawing = false;
    }

    void paintEvent(QPaintEvent*) override
    {
        QPainter(this).drawImage(0, 0, frame);
    }

    void mouse(const QPoint& pos, Qt::MouseButtons buttons, Qt::KeyboardModifiers mods, QPoint wheel = {})
    {
        if (drawing)
            return;
        const uint32_t mask = (buttons.testFlag(Qt::LeftButton) ? ysfx_button_left : 0)
                            | (buttons.testFlag(Qt::MiddleButton) ? ysfx_button_middle : 0)
                            | (buttons.testFlag(Qt::RightButton) ? ysfx_button_right : 0);
        ysfx_gfx_update_mouse(effect.get(), modifiers(mods), pos.x(), pos.y(), mask,
                              wheel.y() / 120.0, wheel.x() / 120.0);
    }

    void mouseMoveEvent(QMouseEvent* e) override { mouse(e->pos(), e->buttons(), e->modifiers()); }
    void mousePressEvent(QMouseEvent* e) override { mouseMoveEvent(e); draw(); }
    void mouseReleaseEvent(QMouseEvent* e) override { mouseMoveEvent(e); draw(); }
    void leaveEvent(QEvent*) override { mouse({-1, -1}, QApplication::mouseButtons(), QApplication::keyboardModifiers()); }
    void wheelEvent(QWheelEvent* e) override
    {
        mouse(e->position().toPoint(), e->buttons(), e->modifiers(), e->angleDelta());
    }

    void key(QKeyEvent* e, bool pressed)
    {
        if (drawing)
            return;
        const int k = e->key();
        uint32_t code = e->text().isEmpty() ? 0 : e->text().front().unicode();
        if (k >= Qt::Key_F1 && k <= Qt::Key_F12)
            code = ysfx_key_f1 + k - Qt::Key_F1;
        else if (k >= Qt::Key_Left && k <= Qt::Key_PageDown)
            code = ysfx_key_left + k - Qt::Key_Left;
        else if (k == Qt::Key_Home) code = ysfx_key_home;
        else if (k == Qt::Key_End) code = ysfx_key_end;
        else if (k == Qt::Key_Insert) code = ysfx_key_insert;
        else if (k == Qt::Key_Delete) code = ysfx_key_delete;
        else if (k == Qt::Key_Escape) code = ysfx_key_escape;
        if (code)
            ysfx_gfx_add_key(effect.get(), modifiers(e->modifiers()), code, pressed);
    }

    void keyPressEvent(QKeyEvent* e) override { key(e, true); }
    void keyReleaseEvent(QKeyEvent* e) override { key(e, false); }
    void showEvent(QShowEvent*) override { timer.start(33); }
    void hideEvent(QHideEvent*) override { timer.stop(); mouse({-1, -1}, {}, {}); }

public:
    CarlaJsfxEditor(ysfx_t* fx, QScrollArea* window)
        : effect(fx)
    {
        ysfx_add_ref(fx);
        uint32_t dim[2] = {};
        ysfx_get_gfx_dim(fx, dim);
        setMinimumSize(dim[0] ? qMin(dim[0], 4096u) : 640, dim[1] ? qMin(dim[1], 4096u) : 400);
        setMaximumSize(4096, 4096);
        setAccessibleName(QString::fromUtf8(ysfx_get_name(fx)));
        setMouseTracking(true);
        setFocusPolicy(Qt::StrongFocus);
        connect(&timer, &QTimer::timeout, this, &CarlaJsfxEditor::draw);
        window->setAttribute(Qt::WA_QuitOnClose, false);
        window->setFrameShape(QFrame::NoFrame);
        window->setWidgetResizable(true);
        window->setWidget(this);
        const QSize available = window->screen()->availableGeometry().size() * 0.9;
        QSize initial = minimumSize();
        if (initial.height() > available.height())
            initial.rwidth() += window->verticalScrollBar()->sizeHint().width();
        if (initial.width() > available.width())
            initial.rheight() += window->horizontalScrollBar()->sizeHint().height();
        window->resize(initial.boundedTo(available));
    }
};
