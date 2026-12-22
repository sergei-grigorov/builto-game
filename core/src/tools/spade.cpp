#include "builto/tools/spade.hpp"

#include <cmath>

namespace builto::tools {
namespace {

/// Положе этого - земля под ногами, а не стена. Чуть меньше 45 градусов от вертикали.
constexpr double kFloorNormal = 0.72;
constexpr double kCeilingNormal = -0.6;
/// До этой высоты над ступнями удар в стену ведёт проход.
constexpr double kPassageReach = 2.0;
constexpr double kPassageBelow = 0.35;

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
    if (hit.normal.y > kFloorNormal) {
        dig.cut = commands::Cut::Pit;
    } else if (hit.normal.y > kCeilingNormal && above > -kPassageBelow && above < kPassageReach &&
               flat > 0.3) {
        dig.cut = commands::Cut::Passage;
        dig.heading_x = static_cast<std::int32_t>(std::lround(direction.x / flat * 1024));
        dig.heading_z = static_cast<std::int32_t>(std::lround(direction.z / flat * 1024));
    }
    return dig;
}

} // namespace builto::tools
