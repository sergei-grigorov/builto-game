#include "builto/character/character.hpp"

#include <algorithm>
#include <array>
#include <cmath>

namespace builto::character {
namespace {

/// Круче 50 градусов стоять нельзя: косинус угла склона.
constexpr double kStandCosine = 0.643;
/// До 25 градусов склон не замедляет.
constexpr double kEasyCosine = 0.906;
/// На сколько тело прижимается к земле при спуске, чтобы не подпрыгивать на неровностях.
constexpr double kSnapDistance = 0.25;
constexpr double kGroundAcceleration = 45.0;
constexpr double kAirAcceleration = 10.0;
constexpr double kMaxFallSpeed = 40.0;
/// За один подшаг тело проходит меньше радиуса, поэтому не проскакивает сквозь землю.
constexpr double kMaxStepLength = Character::kRadius * 0.5;

/// Центры шаров, из которых сложено тело, от ступней вверх.
constexpr std::array<double, 4> kSpheres{Character::kRadius, 0.7, 1.1,
                                         Character::kHeight - Character::kRadius};

Vec3d gradient(const terrain::SolidField& field, Vec3d p) noexcept {
    constexpr double kProbe = 0.05;
    return normalized(
        Vec3d{field.distance({p.x + kProbe, p.y, p.z}) - field.distance({p.x - kProbe, p.y, p.z}),
              field.distance({p.x, p.y + kProbe, p.z}) - field.distance({p.x, p.y - kProbe, p.z}),
              field.distance({p.x, p.y, p.z + kProbe}) - field.distance({p.x, p.y, p.z - kProbe})});
}

} // namespace

void Character::place(Vec3d feet) noexcept {
    feet_ = feet;
    velocity_ = {};
    ground_normal_ = {0, 1, 0};
    grounded_ = false;
    sliding_ = false;
}

void Character::steer(const Intent& intent, double seconds) noexcept {
    double wish_x = intent.move_x;
    double wish_z = intent.move_z;
    const double tilt = std::hypot(wish_x, wish_z);
    if (tilt > 1.0) {
        wish_x /= tilt;
        wish_z /= tilt;
    }
    double speed = intent.run ? kRunSpeed : kWalkSpeed;
    if (grounded_) {
        // Замедляет только подъём: идти вниз или поперёк склона так же легко, как по ровному.
        const double uphill = -(ground_normal_.x * wish_x + ground_normal_.z * wish_z);
        if (uphill > 0) {
            const double steepness = std::clamp(
                (kEasyCosine - ground_normal_.y) / (kEasyCosine - kStandCosine), 0.0, 1.0);
            speed *= 1.0 - 0.6 * steepness;
        }
    }
    const double change = (grounded_ ? kGroundAcceleration : kAirAcceleration) * seconds;
    const double dx = wish_x * speed - velocity_.x;
    const double dz = wish_z * speed - velocity_.z;
    const double gap = std::hypot(dx, dz);
    const double share = gap > change ? change / gap : 1.0;
    velocity_.x += dx * share;
    velocity_.z += dz * share;
}

Character::Contact Character::push_out(const terrain::SolidField& field) noexcept {
    Contact contact;
    for (int pass = 0; pass < 4; ++pass) {
        bool moved = false;
        for (const double offset : kSpheres) {
            const Vec3d centre{feet_.x, feet_.y + offset, feet_.z};
            const double depth = kRadius - field.distance(centre);
            if (depth <= 0) {
                continue;
            }
            const Vec3d normal = gradient(field, centre);
            feet_ = feet_ + normal * depth;
            moved = true;
            if (!contact.touching || normal.y > contact.normal.y) {
                contact.normal = normal;
            }
            contact.touching = true;
            const double into = dot(velocity_, normal);
            if (into < 0) {
                velocity_ = velocity_ - normal * into;
            }
        }
        if (!moved) {
            break;
        }
    }
    contact.standing = contact.touching && contact.normal.y >= kStandCosine;
    return contact;
}

void Character::step(const Intent& intent, const terrain::SolidField& field,
                     double seconds) noexcept {
    if (!sliding_) {
        steer(intent, seconds);
    }
    bool jumped = false;
    if (intent.jump && grounded_) {
        velocity_.y = std::sqrt(2 * kGravity * kJumpHeight);
        grounded_ = false;
        jumped = true;
    }
    const bool was_grounded = grounded_;

    // На земле скорость направлена вдоль склона: шаг не отрывает от него и не вдавливает.
    if (was_grounded) {
        velocity_.y =
            -(velocity_.x * ground_normal_.x + velocity_.z * ground_normal_.z) / ground_normal_.y;
    } else {
        velocity_.y = std::max(velocity_.y - kGravity * seconds, -kMaxFallSpeed);
    }

    const double path = length(velocity_) * seconds;
    const int parts = std::max(1, static_cast<int>(std::ceil(path / kMaxStepLength)));
    Contact contact;
    for (int part = 0; part < parts; ++part) {
        feet_ = feet_ + velocity_ * (seconds / parts);
        const Contact now = push_out(field);
        if (now.touching) {
            contact = now;
        }
    }

    if (!contact.touching && was_grounded && !jumped) {
        const double gap = field.distance({feet_.x, feet_.y + kRadius, feet_.z}) - kRadius;
        if (gap < kSnapDistance) {
            const Vec3d normal = gradient(field, {feet_.x, feet_.y + kRadius, feet_.z});
            if (normal.y >= kStandCosine) {
                feet_.y -= gap / normal.y;
                contact = {normal, true, true};
            }
        }
    }
    grounded_ = contact.standing && !(jumped && velocity_.y > 0);
    sliding_ = contact.touching && !contact.standing;
    if (contact.touching) {
        ground_normal_ = contact.normal;
    }
}

} // namespace builto::character
