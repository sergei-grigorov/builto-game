#pragma once

#include "builto/foundation/vec3.hpp"
#include "builto/terrain/solid_field.hpp"

#include <array>

namespace builto::character {

/// Что игрок хочет сделать в этот тик.
struct Intent {
    double move_x = 0; ///< Направление в мире. Длина до 1: насколько отклонён джойстик.
    double move_z = 0;
    bool run = false;
    bool jump = false;
    bool crouch = false; ///< Присесть, даже если потолок позволяет стоять.
    double burden = 0; ///< Насколько полон мешок, от 0 до 1.
};

/// Тело игрока: ходьба, бег, прыжок, сползание с крутых склонов. Под низким потолком само
/// пригибается вплоть до ползания, на край не выше груди подтягивается.
/// Движется постоянными тиками, землю только читает.
class Character {
public:
    static constexpr double kStandHeight = 2.0;
    static constexpr double kCrouchHeight = 1.25;
    static constexpr double kCrawlHeight = 0.5;
    static constexpr double kRadius = 0.3;
    static constexpr double kWalkSpeed = 4.3;
    static constexpr double kRunSpeed = 6.5;
    static constexpr double kJumpHeight = 0.55;
    static constexpr double kGravity = 20.0;
    /// Уступ, на который игрок шагает не замечая.
    static constexpr double kStepHeight = 0.5;
    /// Край, на который он подтягивается прыжком.
    static constexpr double kPullHeight = 1.35;

    /// Поставить ступнями в точку и остановить.
    void place(Vec3d feet) noexcept;

    /// Один тик движения.
    void step(const Intent& intent, const terrain::SolidField& field, double seconds);

    [[nodiscard]] Vec3d feet() const noexcept { return feet_; }
    [[nodiscard]] Vec3d velocity() const noexcept { return velocity_; }
    [[nodiscard]] bool grounded() const noexcept { return grounded_; }
    /// Текущий рост: 2 метра стоя, 0,5 ползком.
    [[nodiscard]] double height() const noexcept { return height_; }
    /// Стоя глаза на 15 сантиметров ниже макушки, ползком - на 20: иначе они уходят в потолок.
    [[nodiscard]] double eye_height() const noexcept {
        return 0.3 + (height_ - kCrawlHeight) * (1.55 / (kStandHeight - kCrawlHeight));
    }

private:
    struct Contact {
        Vec3d normal{0, 1, 0};
        bool touching = false;
        bool standing = false;
    };

    struct Climb {
        bool active = false;
        Vec3d target;
    };

    void steer(const Intent& intent, double seconds) noexcept;
    void adjust_height(const Intent& intent, const terrain::SolidField& field, double seconds);
    [[nodiscard]] Contact push_out(const terrain::SolidField& field);
    [[nodiscard]] Contact settle_down(const terrain::SolidField& field);
    [[nodiscard]] bool begin_climb(Vec3d heading, double lowest, double highest,
                                   const terrain::SolidField& field);
    void continue_climb(double seconds);

    Vec3d feet_{};
    Vec3d velocity_{};
    Vec3d ground_normal_{0, 1, 0};
    double height_ = kStandHeight;
    Climb climb_;
    bool grounded_ = false;
    bool sliding_ = false;
};

} // namespace builto::character
