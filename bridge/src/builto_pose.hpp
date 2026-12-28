#pragma once
#include <godot_cpp/classes/ref_counted.hpp>
#include <godot_cpp/classes/skeleton3d.hpp>
#include <godot_cpp/variant/packed_int32_array.hpp>
#include <godot_cpp/variant/packed_vector3_array.hpp>
#include <godot_cpp/variant/quaternion.hpp>
#include <godot_cpp/variant/typed_array.hpp>

#include <cstdint>
#include <vector>

namespace builto::bridge {

/// Поза скелета: сглаживание и решение, отдавать ли её движку. Любая тронутая кость заставляет
/// движок заново сложить весь скелет, а дыхание стоящего поодаль - сотые доли точки экрана. Ошибка
/// не копится: сглаживание идёт по своей позе, не по отданной. Все вызовы возвращают, сменилось ли
/// что-то на экране.
class BuiltoPose : public godot::RefCounted {
    GDCLASS(BuiltoPose, godot::RefCounted)

public:
    /// Скелет держит эту позу у себя и живёт не меньше её. rest - места костей в покое.
    void setup(godot::Skeleton3D* skeleton, const godot::PackedVector3Array& rest);
    /// Какие кости водит walk(): таз, левая и правая нога, грудь, левая и правая рука, голова.
    void track(const godot::PackedInt32Array& bones);
    /// Четверть точки экрана на таком удалении, рад и м; 0 - неизвестно, отдаётся всё.
    bool set_fine(double fine);
    /// Повернуть кость; k - насколько быстро, 1 - сразу.
    bool pose(int bone, godot::Vector3 euler, double k);
    bool turn_to(int bone, const godot::Quaternion& q);
    /// Сдвиг кости от её места.
    bool shift(int bone, godot::Vector3 by, double k);
    /// Отдать скелету всё придержанное.
    bool settle();
    /// Обычный шаг и стойка человека одним вызовом. s - синус шага, a - насколько идёт, run -
    /// насколько бежит. carry: 0 - руки свободны, 1 - ноша перед собой, 2 - на плече.
    bool walk(double k, double head_k, double s, double swing, double a, double run, double leg,
              double sole, double look, double tm, int carry);
    /// То же вместе с самим шагом: по скорости sp считает размах, круг ноги и сглаживание. phase -
    /// где нога в круге. Отдаёт [новое место ноги в круге, сменилось ли что на экране].
    godot::Vector2 stroll(double dt, double sp, double phase, bool snap, double leg, double sole,
                          double look, double tm, int carry);
    [[nodiscard]] godot::Quaternion turned(int bone) const;
    [[nodiscard]] godot::TypedArray<godot::Quaternion> wanted() const;
    [[nodiscard]] godot::TypedArray<godot::Quaternion> given() const;
    [[nodiscard]] double fine() const { return fine_; }
    [[nodiscard]] double late_fine() const { return late_fine_; }

protected:
    static void _bind_methods();

private:
    struct Bone {
        godot::Quaternion now, put; // какая должна быть и какая отдана
        godot::Vector3 at, stood;   // то же про место
        godot::Vector3 rest;
    };

    [[nodiscard]] bool has(int bone) const {
        return bone >= 0 && static_cast<std::size_t>(bone) < bones_.size();
    }
    /// Разница мала - придержать. Иначе в этом кадре скелет уже тронут, и остальные кости идут
    /// следом сразу.
    [[nodiscard]] bool holds(double off, double most, bool& stirred);

    godot::Skeleton3D* skeleton_ = nullptr;
    std::vector<Bone> bones_;
    int track_[7] = {-1, -1, -1, -1, -1, -1, -1};
    double fine_ = 0.0;
    double late_fine_ = 0.0;
    bool late_ = false;
    std::uint64_t moved_ = UINT64_MAX;
};

} // namespace builto::bridge
