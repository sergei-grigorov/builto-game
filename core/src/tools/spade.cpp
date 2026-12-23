#include "builto/tools/spade.hpp"

#include <algorithm>
#include <cmath>

namespace builto::tools {
namespace {

/// Положе этого - земля под ногами, а не стена.
constexpr double kFloorNormal = 0.72;
/// Настолько ниже ступней стенку срезают сверху, а не ведут из неё проход.
constexpr double kBelowFeet = 0.6;
/// Проход идёт ровно, пока взгляд между этими наклонами. В стену обычно смотрят чуть вниз.
constexpr double kLevelUp = 0.25;
constexpr double kLevelDown = -0.45;
/// Круче 32 градусов проход не бывает: по нему ещё можно ходить.
constexpr int kSteepest = 5;
constexpr int kSlopeStep = 128; ///< Уклоны кратны одной восьмой.

terrain::Point to_point(Vec3d v) {
    const auto coord = [](double value) {
        return static_cast<Coord>(std::floor(value * static_cast<double>(kUnitsPerMetre)));
    };
    return {coord(v.x), coord(v.y), coord(v.z)};
}

} // namespace

commands::Dig plan_blow(const terrain::Hit& hit, Vec3d direction, Vec3d feet) {
    commands::Dig dig;
    dig.target = to_point(hit.position);
    dig.feet = to_point(feet);
    const double flat = std::hypot(direction.x, direction.z);
    const double above = hit.position.y - feet.y;
    if (flat > 0.05) {
        dig.heading_x = static_cast<std::int32_t>(std::lround(direction.x / flat * 1024));
        dig.heading_z = static_cast<std::int32_t>(std::lround(direction.z / flat * 1024));
    }
    const double pitch = direction.y / std::max(flat, 0.05); // Подъём взгляда на метр пути.
    if (hit.normal.y > kFloorNormal) {
        dig.cut = commands::Cut::Pit;
    } else if (above < -kBelowFeet && hit.normal.y > -0.5) {
        dig.cut = commands::Cut::Shave;
    } else {
        dig.cut = commands::Cut::Passage;
        double tilt = 0;
        if (pitch > kLevelUp) {
            tilt = pitch - 0.1;
        } else if (pitch < kLevelDown) {
            tilt = pitch + 0.25;
        }
        if (tilt != 0 && flat > 0.3) {
            const int steps = static_cast<int>(std::lround(tilt / 0.125));
            dig.slope = std::clamp(steps, -kSteepest, kSteepest) * kSlopeStep;
        }
    }
    return dig;
}

} // namespace builto::tools
