#pragma once

#include "builto/foundation/vec3.hpp"
#include "builto/terrain/solid_field.hpp"

namespace builto::character {

/// Что игрок хочет сделать в этот тик.
struct Intent {
    double move_x = 0; ///< Направление в мире. Длина до 1: насколько отклонён джойстик.
    double move_z = 0;
    bool run = false;
    bool jump = false;
};

/// Тело игрока: рост 1,8 метра, ходьба, бег, прыжок, сползание с крутых склонов.
/// Движется постоянными тиками, землю только читает.
class Character {
public:
    static constexpr double kHeight = 1.8;
    static constexpr double kEyeHeight = 1.65;
    static constexpr double kRadius = 0.3;
    static constexpr double kWalkSpeed = 4.3;
    static constexpr double kRunSpeed = 6.5;
    static constexpr double kJumpHeight = 0.55;
    static constexpr double kGravity = 20.0;

    /// Поставить ступнями в точку и остановить.
    void place(Vec3d feet) noexcept;

    /// Один тик движения.
    void step(const Intent& intent, const terrain::SolidField& field, double seconds) noexcept;

    [[nodiscard]] Vec3d feet() const noexcept { return feet_; }
    [[nodiscard]] Vec3d velocity() const noexcept { return velocity_; }
    [[nodiscard]] bool grounded() const noexcept { return grounded_; }

private:
    struct Contact {
        Vec3d normal{0, 1, 0};
        bool touching = false;
        bool standing = false;
    };

    [[nodiscard]] Contact push_out(const terrain::SolidField& field) noexcept;
    void steer(const Intent& intent, double seconds) noexcept;

    Vec3d feet_{};
    Vec3d velocity_{};
    Vec3d ground_normal_{0, 1, 0};
    bool grounded_ = false;
    bool sliding_ = false;
};

} // namespace builto::character
