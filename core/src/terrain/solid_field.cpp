#include "builto/terrain/solid_field.hpp"

#include <cmath>

namespace builto::terrain {

double HillsField::surface(double x, double z) const noexcept {
    // Высоты в четырёх узлах через 6 сантиметров, между ними плавно: иначе округление координат
    // чувствовалось бы под ногами мелкой дрожью.
    constexpr Coord kStep = 16;
    const double grid_x = x * static_cast<double>(kUnitsPerMetre) / kStep;
    const double grid_z = z * static_cast<double>(kUnitsPerMetre) / kStep;
    const double base_x = std::floor(grid_x);
    const double base_z = std::floor(grid_z);
    const double u = grid_x - base_x;
    const double v = grid_z - base_z;
    const Coord cx = static_cast<Coord>(base_x) * kStep;
    const Coord cz = static_cast<Coord>(base_z) * kStep;
    const double near_edge =
        generator_.height(cx, cz) * (1 - u) + generator_.height(cx + kStep, cz) * u;
    const double far_edge =
        generator_.height(cx, cz + kStep) * (1 - u) + generator_.height(cx + kStep, cz + kStep) * u;
    return (near_edge * (1 - v) + far_edge * v) / kFinePerMetre;
}

double HillsField::distance(Vec3d point) const noexcept {
    constexpr double kProbe = 0.25;
    const double here = surface(point.x, point.z);
    const double slope_x = (surface(point.x + kProbe, point.z) - here) / kProbe;
    const double slope_z = (surface(point.x, point.z + kProbe) - here) / kProbe;
    // До склона по прямой ближе, чем по вертикали.
    return (point.y - here) / std::sqrt(1 + slope_x * slope_x + slope_z * slope_z);
}

} // namespace builto::terrain
