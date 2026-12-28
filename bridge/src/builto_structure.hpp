#pragma once
#include "builto/hull.hpp"

#include <godot_cpp/classes/ref_counted.hpp>
#include <godot_cpp/variant/dictionary.hpp>

#include <thread>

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
    void remove(int id) {
        home();
        s_.remove(id);
    }
    void set_grounded(int id, bool v) {
        home();
        s_.set_grounded(id, v);
    }
    void set_extra(int id, double v) {
        home();
        s_.set_extra(id, static_cast<float>(v));
    }
    void set_loose(int id, int v) {
        home();
        s_.set_loose(id, static_cast<std::uint8_t>(v));
    }
    [[nodiscard]] godot::PackedInt32Array neighbors(int id) const;
    [[nodiscard]] godot::PackedInt32Array cluster(int id, int limit) const;
    [[nodiscard]] godot::PackedInt32Array near(godot::Vector3 p, double r) const;
    [[nodiscard]] godot::Dictionary solve(const godot::PackedInt32Array& seeds) const;
    void clear() {
        home();
        s_.clear();
    }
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

    Structure s_;
    std::thread::id home_ = std::this_thread::get_id();
};

} // namespace builto::bridge
