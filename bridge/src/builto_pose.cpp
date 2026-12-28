#include "builto_pose.hpp"

#include <godot_cpp/classes/engine.hpp>
#include <godot_cpp/core/class_db.hpp>

#include <algorithm>
#include <cmath>

using namespace godot;

namespace builto::bridge {

void BuiltoPose::setup(Skeleton3D* skeleton, const PackedVector3Array& rest) {
    skeleton_ = skeleton;
    bones_.assign(static_cast<std::size_t>(rest.size()), {});
    for (std::size_t i = 0; i < bones_.size(); ++i) {
        const Vector3 at = rest[static_cast<std::int64_t>(i)];
        bones_[i].at = bones_[i].stood = bones_[i].rest = at;
    }
    late_ = false;
    moved_ = UINT64_MAX;
}

void BuiltoPose::track(const PackedInt32Array& bones) {
    for (int i = 0; i < 7; ++i) {
        track_[i] = i < bones.size() ? bones[i] : -1;
    }
}

bool BuiltoPose::set_fine(double fine) {
    fine_ = fine;
    // Подошли ближе, а позу больше никто не меняет: лежит или спит.
    return late_ && fine_ < late_fine_ * 0.5 && settle();
}

bool BuiltoPose::holds(double off, double most, bool& stirred) {
    if (fine_ <= 0.0) {
        return false;
    }
    const std::uint64_t frame = Engine::get_singleton()->get_process_frames();
    if (moved_ == frame) {
        return false;
    }
    if (off < most) {
        if (!late_) {
            late_ = true;
            late_fine_ = fine_;
        }
        return true;
    }
    moved_ = frame;
    stirred = settle();
    return false;
}

bool BuiltoPose::turn_to(int bone, const Quaternion& q) {
    if (!has(bone) || skeleton_ == nullptr) {
        return false;
    }
    Bone& b = bones_[static_cast<std::size_t>(bone)];
    b.now = q;
    bool stirred = false;
    // Разность кватернионов - половина угла.
    if (holds((q - b.put).length_squared(), fine_ * fine_ * 0.25, stirred)) {
        return false;
    }
    if (b.put != q) {
        stirred = true;
        b.put = q;
        skeleton_->set_bone_pose_rotation(bone, q);
    }
    return stirred;
}

bool BuiltoPose::pose(int bone, Vector3 euler, double k) {
    if (!has(bone)) {
        return false;
    }
    const Quaternion to = Quaternion::from_euler(euler);
    return turn_to(
        bone, k < 1.0 ? bones_[static_cast<std::size_t>(bone)].now.slerp(to, static_cast<real_t>(k))
                      : to);
}

bool BuiltoPose::shift(int bone, Vector3 by, double k) {
    if (!has(bone) || skeleton_ == nullptr) {
        return false;
    }
    Bone& b = bones_[static_cast<std::size_t>(bone)];
    b.at = b.at.lerp(b.rest + by, static_cast<real_t>(k));
    bool stirred = false;
    if (holds(b.at.distance_squared_to(b.stood), fine_ * fine_, stirred)) {
        return false;
    }
    if (b.stood != b.at) {
        stirred = true;
        b.stood = b.at;
        skeleton_->set_bone_pose_position(bone, b.at);
    }
    return stirred;
}

bool BuiltoPose::settle() {
    if (!late_ || skeleton_ == nullptr) {
        return false;
    }
    late_ = false;
    for (std::size_t i = 0; i < bones_.size(); ++i) {
        Bone& b = bones_[i];
        if (b.put != b.now) {
            b.put = b.now;
            skeleton_->set_bone_pose_rotation(static_cast<int>(i), b.now);
        }
        if (b.stood != b.at) {
            b.stood = b.at;
            skeleton_->set_bone_pose_position(static_cast<int>(i), b.at);
        }
    }
    return true;
}

bool BuiltoPose::walk(double k, double head_k, double s, double swing, double a, double run,
                      double leg, double sole, double look, double tm, int carry) {
    const auto v = [](double x, double y, double z) {
        return Vector3(static_cast<real_t>(x), static_cast<real_t>(y), static_cast<real_t>(z));
    };
    bool on = shift(track_[0], v(0, -leg * (1.0 - std::cos(s * swing)) * a - sole, 0), k);
    on |= pose(track_[0], v(-run * 0.08, -s * 0.06 * a, 0), k);
    on |= pose(track_[1], v(s * swing * a, 0, 0), k);
    on |= pose(track_[2], v(-s * swing * a, 0, 0), k);
    on |= pose(track_[3], v(0, s * 0.09 * a, 0), k);
    const double calm = std::sin(tm * 1.7);
    for (int q = 0; q < 2; ++q) {
        const double o = q == 1 ? 1.0 : -1.0;
        if (carry != 0) {
            // Бревно держит на плече, камень - перед собой.
            on |= pose(track_[4 + q], v(carry == 2 ? (q == 1 ? 2.35 : 0.5) : 1.15, 0, 0.10 * o), k);
        } else {
            on |= pose(track_[4 + q],
                       v(s * o * swing * 0.95 * a + calm * 0.03, 0,
                         (0.05 + calm * 0.025 + 0.06 * run) * o),
                       k);
        }
    }
    on |= pose(
        track_[6],
        v(std::sin(tm * 0.7) * 0.05 + run * 0.06, look - s * 0.06 * a, std::sin(tm * 0.43) * 0.03),
        head_k);
    return on;
}

Vector2 BuiltoPose::stroll(double dt, double sp, double phase, bool snap, double leg, double sole,
                           double look, double tm, int carry) {
    constexpr double TURN = 6.283185307179586;
    const double a = std::clamp(sp / 0.9, 0.0, 1.0);
    const double run = std::clamp((sp - 2.2) / 2.2, 0.0, 1.0);
    const double k = snap ? 1.0 : 1.0 - std::exp(-dt * 14.0);
    const double swing = (0.55 + (0.95 - 0.55) * run) * (0.6 + (1.0 - 0.6) * a);
    // Какой частью круга живёт нога, чтобы стопа не скользила, см. Limbs.turn.
    phase = std::fmod(phase + sp * dt * TURN / std::max(0.05, 4.0 * leg * std::sin(swing)), TURN);
    const bool on = walk(k, 1.0 - std::exp(-dt * 5.0), std::sin(phase), swing, a, run, leg, sole,
                         look, tm, carry);
    return Vector2(static_cast<real_t>(phase), on ? 1.0F : 0.0F);
}

Quaternion BuiltoPose::turned(int bone) const {
    return has(bone) ? bones_[static_cast<std::size_t>(bone)].now : Quaternion();
}

TypedArray<Quaternion> BuiltoPose::wanted() const {
    TypedArray<Quaternion> out;
    for (const Bone& b : bones_) {
        out.push_back(b.now);
    }
    return out;
}

TypedArray<Quaternion> BuiltoPose::given() const {
    TypedArray<Quaternion> out;
    for (const Bone& b : bones_) {
        out.push_back(b.put);
    }
    return out;
}

void BuiltoPose::_bind_methods() {
    ClassDB::bind_method(D_METHOD("setup", "skeleton", "rest"), &BuiltoPose::setup);
    ClassDB::bind_method(D_METHOD("track", "bones"), &BuiltoPose::track);
    ClassDB::bind_method(D_METHOD("set_fine", "fine"), &BuiltoPose::set_fine);
    ClassDB::bind_method(D_METHOD("pose", "bone", "euler", "k"), &BuiltoPose::pose);
    ClassDB::bind_method(D_METHOD("turn_to", "bone", "q"), &BuiltoPose::turn_to);
    ClassDB::bind_method(D_METHOD("shift", "bone", "by", "k"), &BuiltoPose::shift);
    ClassDB::bind_method(D_METHOD("settle"), &BuiltoPose::settle);
    ClassDB::bind_method(D_METHOD("walk", "k", "head_k", "s", "swing", "a", "run", "leg", "sole",
                                  "look", "tm", "carry"),
                         &BuiltoPose::walk);
    ClassDB::bind_method(
        D_METHOD("stroll", "dt", "sp", "phase", "snap", "leg", "sole", "look", "tm", "carry"),
        &BuiltoPose::stroll);
    ClassDB::bind_method(D_METHOD("turned", "bone"), &BuiltoPose::turned);
    ClassDB::bind_method(D_METHOD("wanted"), &BuiltoPose::wanted);
    ClassDB::bind_method(D_METHOD("given"), &BuiltoPose::given);
    ClassDB::bind_method(D_METHOD("fine"), &BuiltoPose::fine);
    ClassDB::bind_method(D_METHOD("late_fine"), &BuiltoPose::late_fine);
}

} // namespace builto::bridge
