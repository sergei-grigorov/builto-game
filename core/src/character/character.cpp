#include "builto/character/character.hpp"

#include <algorithm>
#include <cmath>

namespace builto::character {
namespace {

using terrain::SolidField;

/// Круче 50 градусов стоять нельзя: косинус угла склона.
constexpr double kStandCosine = 0.643;
/// До 25 градусов склон не замедляет.
constexpr double kEasyCosine = 0.906;
/// На сколько тело прижимается к земле при спуске, чтобы не подпрыгивать на неровностях.
constexpr double kSnapDistance = 0.25;
constexpr double kGroundAcceleration = 45.0;
constexpr double kAirAcceleration = 10.0;
constexpr double kMaxFallSpeed = 40.0;
constexpr double kMaxStepLength = 0.12;
constexpr double kStoopSpeed = 6.0; ///< Как быстро пригибается, м/с.
constexpr double kRiseSpeed = 3.0;
constexpr double kClimbSpeed = 3.2;
constexpr double kTouch = 1e-3;

constexpr double kSlant = 0.70710678118654752;
constexpr double kCorner = 0.57735026918962576;

/// Куда щупать землю вокруг шара: оси, рёбра и углы куба.
constexpr std::array<Vec3d, 26> kFeelers{{
    {0, -1, 0},
    {1, 0, 0},
    {-1, 0, 0},
    {0, 0, 1},
    {0, 0, -1},
    {0, 1, 0},
    {kSlant, -kSlant, 0},
    {-kSlant, -kSlant, 0},
    {0, -kSlant, kSlant},
    {0, -kSlant, -kSlant},
    {kSlant, 0, kSlant},
    {kSlant, 0, -kSlant},
    {-kSlant, 0, kSlant},
    {-kSlant, 0, -kSlant},
    {kSlant, kSlant, 0},
    {-kSlant, kSlant, 0},
    {0, kSlant, kSlant},
    {0, kSlant, -kSlant},
    {kCorner, -kCorner, kCorner},
    {kCorner, -kCorner, -kCorner},
    {-kCorner, -kCorner, kCorner},
    {-kCorner, -kCorner, -kCorner},
    {kCorner, kCorner, kCorner},
    {kCorner, kCorner, -kCorner},
    {-kCorner, kCorner, kCorner},
    {-kCorner, kCorner, -kCorner},
}};

/// Тело сложено из шаров один над другим.
struct Body {
    double radius;
    int count;
    double spacing;

    explicit Body(double height)
        : radius(std::min(Character::kRadius, height / 2)),
          count(1 + static_cast<int>(std::ceil((height - 2 * radius) / 0.42 - 1e-9))),
          spacing(count > 1 ? (height - 2 * radius) / (count - 1) : 0) {}

    [[nodiscard]] Vec3d centre(Vec3d feet, int index) const {
        return {feet.x, feet.y + radius + spacing * index, feet.z};
    }
};

struct Overlap {
    double depth = 0;
    Vec3d normal{0, 1, 0};
};

/// Насколько шар зашёл в землю и куда его вытолкнуть.
Overlap overlap_of(const SolidField& field, Vec3d centre, double radius) {
    if (field.distance(centre) > radius) {
        return {}; // Величина бывает только занижена, поэтому шар точно свободен.
    }
    double deepest = -kTouch;
    Vec3d worst{};
    for (const Vec3d& feeler : kFeelers) {
        const double gap = field.distance(centre + feeler * radius);
        if (gap < deepest) {
            deepest = gap;
            worst = feeler;
        }
    }
    if (worst == Vec3d{}) {
        return {};
    }
    // Щупы стоят через 45 градусов, поэтому уточняем точку касания по нормали поверхности.
    const Vec3d normal = field.outward(centre + worst * radius);
    const double refined = field.distance(centre - normal * radius);
    const double depth = refined < 0 ? -refined : -deepest * std::max(0.0, -dot(worst, normal));
    return {std::min(depth, radius * 0.5), normal};
}

bool fits(const SolidField& field, Vec3d feet, double height) {
    const Body body(height);
    // Чуть тоньше тела: шероховатая стенка не мешает.
    const double radius = body.radius * 0.88;
    for (int i = 0; i < body.count; ++i) {
        const Vec3d centre = body.centre(feet, i);
        if (field.distance(centre) > radius) {
            continue;
        }
        for (const Vec3d& feeler : kFeelers) {
            if (field.distance(centre + feeler * radius) < 0) {
                return false;
            }
        }
    }
    return true;
}

/// Просвет от пола до потолка над точкой. Пол ищется около высоты floor_level. Ноль - стена.
double headroom(const SolidField& field, Vec3d place) {
    constexpr double kGrain = 0.05;
    const auto solid = [&](double y) { return field.distance({place.x, y, place.z}) <= 0; };
    double inside = place.y + 0.2;
    while (solid(inside)) {
        inside += kGrain;
        if (inside > place.y + Character::kStepHeight + 0.1) {
            return 0;
        }
    }
    double floor = inside;
    while (floor > place.y - 0.5 && !solid(floor)) {
        floor -= kGrain;
    }
    double ceiling = inside;
    while (ceiling < floor + Character::kStandHeight + 0.1 && !solid(ceiling)) {
        ceiling += kGrain;
    }
    return ceiling - floor - kGrain;
}

} // namespace

void Character::place(Vec3d feet) noexcept {
    feet_ = feet;
    velocity_ = {};
    ground_normal_ = {0, 1, 0};
    height_ = kStandHeight;
    climb_ = {};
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
    // Чем ниже пригнулся, тем медленнее: ползком в четыре раза.
    speed *= 0.25 + 0.75 * (height_ - kCrawlHeight) / (kStandHeight - kCrawlHeight);
    speed *= 1.0 - 0.15 * std::clamp(intent.burden, 0.0, 1.0);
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

void Character::adjust_height(const Intent& intent, const SolidField& field, double seconds) {
    double wanted = intent.crouch ? kCrouchHeight : kStandHeight;
    // Потолок над всем телом: щели, куда не пролезть, не считаем.
    constexpr double kReach = 0.2;
    for (const auto& [dx, dz] :
         {std::array{0.0, 0.0}, std::array{kReach, 0.0}, std::array{-kReach, 0.0},
          std::array{0.0, kReach}, std::array{0.0, -kReach}}) {
        const double space = headroom(field, {feet_.x + dx, feet_.y, feet_.z + dz});
        if (space >= kCrawlHeight - 0.05) {
            wanted = std::min(wanted, space);
        }
    }
    // Впереди низкий проход - пригибаемся заранее, а не стучимся лбом.
    const double tilt = std::hypot(intent.move_x, intent.move_z);
    if (tilt > 0.1) {
        const double ahead_x = intent.move_x / tilt;
        const double ahead_z = intent.move_z / tilt;
        for (const double reach : {0.35, 0.55}) {
            const double space =
                headroom(field, {feet_.x + ahead_x * reach, feet_.y, feet_.z + ahead_z * reach});
            if (space >= kCrawlHeight - 0.05) {
                wanted = std::min(wanted, space);
            }
        }
    }
    wanted = std::clamp(wanted - 0.03, kCrawlHeight, kStandHeight);
    if (wanted < height_) {
        height_ = std::max(wanted, height_ - kStoopSpeed * seconds);
    } else if (wanted > height_) {
        const double taller = std::min(wanted, height_ + kRiseSpeed * seconds);
        if (fits(field, {feet_.x, feet_.y + 0.02, feet_.z}, taller)) {
            height_ = taller;
        }
    }
}

Character::Contact Character::push_out(const SolidField& field) {
    Contact contact;
    const Body body(height_);
    for (int pass = 0; pass < 5; ++pass) {
        bool moved = false;
        for (int i = 0; i < body.count; ++i) {
            const Overlap overlap = overlap_of(field, body.centre(feet_, i), body.radius);
            if (overlap.depth <= 0) {
                continue;
            }
            feet_ = feet_ + overlap.normal * overlap.depth;
            moved = true;
            if (!contact.touching || overlap.normal.y > contact.normal.y) {
                contact.normal = overlap.normal;
            }
            contact.touching = true;
            const double into = dot(velocity_, overlap.normal);
            if (into < 0) {
                velocity_ = velocity_ - overlap.normal * into;
            }
        }
        if (!moved) {
            break;
        }
    }
    contact.standing = contact.touching && contact.normal.y >= kStandCosine;
    return contact;
}

Character::Contact Character::settle_down(const SolidField& field) {
    const Body body(height_);
    const auto touches = [&](double drop) {
        return overlap_of(field, body.centre({feet_.x, feet_.y - drop, feet_.z}, 0), body.radius)
                   .depth > 0;
    };
    double free = 0;
    double blocked = 0;
    for (double drop = 0.02; drop <= kSnapDistance && blocked == 0; drop += 0.06) {
        (touches(drop) ? blocked : free) = drop;
    }
    if (blocked == 0) {
        return {};
    }
    for (int i = 0; i < 6; ++i) {
        const double middle = (free + blocked) / 2;
        (touches(middle) ? blocked : free) = middle;
    }
    const Vec3d low{feet_.x, feet_.y - blocked, feet_.z};
    const Overlap ground = overlap_of(field, body.centre(low, 0), body.radius);
    if (ground.normal.y < kStandCosine) {
        return {};
    }
    feet_.y -= free;
    return {ground.normal, true, true};
}

bool Character::begin_climb(Vec3d heading, double lowest, double highest, const SolidField& field) {
    // Высоту края берём сразу за стенкой, на полшага вперёд.
    const Vec3d ahead = feet_ + heading * (Body(height_).radius + 0.12);
    for (double rise = lowest; rise <= highest; rise += 0.05) {
        const Vec3d ledge{ahead.x, feet_.y + rise, ahead.z};
        // Влезть можно и пригнувшись, но над головой по пути вверх должно быть свободно.
        const double posture = std::min(height_, 1.0);
        if (fits(field, ledge, posture) &&
            fits(field, {feet_.x, feet_.y + rise, feet_.z}, posture)) {
            climb_ = {true, ledge};
            velocity_ = {};
            return true;
        }
    }
    return false;
}

void Character::continue_climb(double seconds) {
    double budget = kClimbSpeed * seconds;
    if (feet_.y < climb_.target.y) {
        const double rise = std::min(budget, climb_.target.y - feet_.y);
        feet_.y += rise;
        budget -= rise;
    }
    const double dx = climb_.target.x - feet_.x;
    const double dz = climb_.target.z - feet_.z;
    const double left = std::hypot(dx, dz);
    if (budget > 0 && left > 0) {
        const double share = std::min(1.0, budget / left);
        feet_.x += dx * share;
        feet_.z += dz * share;
    }
    if (left <= budget) {
        climb_.active = false;
    }
}

void Character::step(const Intent& intent, const SolidField& field, double seconds) {
    adjust_height(intent, field, seconds);
    if (climb_.active) {
        height_ = std::min(height_, std::max(1.0, height_ - kStoopSpeed * seconds));
        continue_climb(seconds);
        grounded_ = true;
        ground_normal_ = {0, 1, 0};
        return;
    }
    if (!sliding_) {
        steer(intent, seconds);
    }

    const double tilt = std::hypot(intent.move_x, intent.move_z);
    const Vec3d heading =
        tilt > 0.1 ? Vec3d{intent.move_x / tilt, 0, intent.move_z / tilt} : Vec3d{};
    bool jumped = false;
    if (intent.jump && grounded_) {
        const bool wall = tilt > 0.1 && !fits(field, feet_ + heading * 0.2 + Vec3d{0, 0.1, 0},
                                              std::min(height_, 1.0));
        if (wall && begin_climb(heading, kStepHeight, kPullHeight, field)) {
            return;
        }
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

    const Vec3d start = feet_;
    const double intended = dot(velocity_, heading) * seconds;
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

    if (was_grounded && !jumped && !contact.standing) {
        const Contact ground = settle_down(field);
        if (ground.touching) {
            contact = ground;
        }
    }
    grounded_ = contact.standing && !(jumped && velocity_.y > 0);
    sliding_ = contact.touching && !contact.standing && !was_grounded;
    if (contact.standing || sliding_) {
        ground_normal_ = contact.normal;
    }

    // Упёрлись в невысокий уступ - шагаем на него.
    if (was_grounded && !jumped && intended > 0.005 &&
        dot(feet_ - start, heading) < intended * 0.4) {
        (void)begin_climb(heading, 0.1, kStepHeight, field);
    }
}

} // namespace builto::character
