#pragma once
#include "builto/hull.hpp"

#include <godot_cpp/classes/ref_counted.hpp>
#include <godot_cpp/variant/dictionary.hpp>

#include <cstdint>
#include <mutex>
#include <thread>
#include <utility>
#include <vector>

namespace builto::bridge {

/// Прочность построек и расчёт корпусов для скриптов.
class BuiltoStructure : public godot::RefCounted {
    GDCLASS(BuiltoStructure, godot::RefCounted)

public:
    /// props: масса, изгиб, сжатие, связь
    void add(int id, const godot::Transform3D& xf, godot::Vector3 size, godot::Vector4 props,
             bool grounded, double press, bool roof, bool pinned);
    /// Много деталей одним вызовом, на каждую 20 чисел: три оси, место, размер, props, press.
    /// flags: 1 - стоит на земле, 2 - кровля, 4 - пришита, остальное - loose, сдвинутое на три.
    void add_many(const godot::PackedInt32Array& ids, const godot::PackedFloat32Array& rows,
                  const godot::PackedByteArray& flags);
    /// Влить кусок, собранный другим потоком, см. Structure::join. Тот поток его уже не трогает.
    void join(const godot::Ref<BuiltoStructure>& other, const godot::PackedInt32Array& ids);
    /// То же в два приёма, см. Structure::lay.
    void lay(const godot::Ref<BuiltoStructure>& other, const godot::PackedInt32Array& ids);
    bool knit(int most) {
        home();
        return s_.knit(static_cast<std::size_t>(most > 0 ? most : 1));
    }
    void remove(int id) {
        home();
        s_.remove(id);
        note({What::remove, id, {}, 0, {}});
    }
    void set_grounded(int id, bool v) {
        home();
        s_.set_grounded(id, v);
        note({What::grounded, id, {}, v ? 1.0F : 0.0F, {}});
    }
    void set_extra(int id, double v) {
        home();
        s_.set_extra(id, static_cast<float>(v));
        note({What::extra, id, {}, static_cast<float>(v), {}});
    }
    void set_loose(int id, int v) {
        home();
        s_.set_loose(id, static_cast<std::uint8_t>(v));
        note({What::loose, id, {}, static_cast<float>(v), {}});
    }
    [[nodiscard]] godot::PackedInt32Array neighbors(int id) const;
    [[nodiscard]] godot::PackedInt32Array cluster(int id, int limit) const;
    [[nodiscard]] godot::PackedInt32Array near(godot::Vector3 p, double r) const;
    [[nodiscard]] godot::Dictionary solve(const godot::PackedInt32Array& seeds) const;
    void clear() {
        home();
        s_.clear();
        note({What::clear, 0, {}, 0, {}});
    }
    /// Только ближние most деталей: сравнить два расклада досок незачем по всему кварталу.
    [[nodiscard]] godot::Dictionary solve_near(const godot::PackedInt32Array& seeds,
                                               int most) const;
    void ground_all(const godot::PackedInt32Array& ids) {
        home();
        for (const int id : ids)
            set_grounded(id, true);
    }
    /// Завести двойника: с этой минуты всё, что меняют здесь, записывается и для него.
    void twin();
    /// Довести двойника до нынешнего вида и посчитать на нём. Можно из любого потока, но не из двух
    /// сразу: второй подождёт. Главный поток тем временем строит и ломает дальше.
    [[nodiscard]] godot::Dictionary solve_aside(const godot::PackedInt32Array& seeds);
    /// Сколько перемен двойник ещё не видел.
    [[nodiscard]] int behind();
    /// Детали судна в его координатах -> столбики (x, z, дно, порог, площадь).
    [[nodiscard]] static godot::PackedFloat32Array
    scan_hull(const godot::TypedArray<godot::Transform3D>& xf,
              const godot::PackedVector3Array& sizes, double cell);
    /// Сколько мкс процессора съел этот поток. Для замеров: на занятой машине часы врут.
    [[nodiscard]] static std::int64_t cpu_time();

protected:
    static void _bind_methods();

private:
    /// Замка здесь нет: спрашивать и менять может только поток, который это завёл. Проверяет
    /// отладочная сборка, в выпуске пусто.
    void home() const;

    enum class What : std::uint8_t { add, join, remove, grounded, extra, loose, clear };
    struct Note {
        What what;
        int id;
        Part part;
        float v;
        std::vector<std::pair<std::int32_t, Part>> many;
    };
    void note(Note n) {
        if (!twinned_)
            return;
        const std::lock_guard lock(notes_lock_);
        notes_.push_back(std::move(n));
    }

    Structure s_;
    bool twinned_ = false;
    std::mutex notes_lock_; // записи: пишет хозяин, забирает тот, кто считает
    std::vector<Note> notes_;
    std::mutex twin_lock_; // двойник: его трогает только solve_aside
    Structure twin_;
    std::thread::id home_ = std::this_thread::get_id();
};

} // namespace builto::bridge
