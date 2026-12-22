#include "builto/terrain/solid_field.hpp"

#include <algorithm>
#include <cmath>

namespace builto::terrain {
namespace {

constexpr double kNodesPerMetre =
    static_cast<double>(kUnitsPerMetre) / static_cast<double>(kVoxelSize);

struct Spot {
    std::int64_t node;
    double share;
};

Spot locate(double metres_value) {
    const double scaled = metres_value * kNodesPerMetre;
    const double base = std::floor(scaled);
    return {static_cast<std::int64_t>(base), scaled - base};
}

} // namespace

Vec3d SolidField::outward(Vec3d p) const {
    constexpr double kProbe = 0.06;
    return normalized(
        Vec3d{distance({p.x + kProbe, p.y, p.z}) - distance({p.x - kProbe, p.y, p.z}),
              distance({p.x, p.y + kProbe, p.z}) - distance({p.x, p.y - kProbe, p.z}),
              distance({p.x, p.y, p.z + kProbe}) - distance({p.x, p.y, p.z - kProbe})});
}

double StoreField::natural_surface(double x, double z) const {
    const Spot sx = locate(x);
    const Spot sz = locate(z);
    const auto height = [&](std::int64_t dx, std::int64_t dz) {
        return static_cast<double>(store_.natural_height(sx.node + dx, sz.node + dz));
    };
    const double near_edge = height(0, 0) * (1 - sx.share) + height(1, 0) * sx.share;
    const double far_edge = height(0, 1) * (1 - sx.share) + height(1, 1) * sx.share;
    return (near_edge * (1 - sz.share) + far_edge * sz.share) / kFinePerMetre;
}

double StoreField::distance(Vec3d point) const {
    const Spot x = locate(point.x);
    const Spot y = locate(point.y);
    const Spot z = locate(point.z);
    const auto edited = [&](std::int64_t corner) {
        return store_.edited(
            {x.node + (corner & 1), y.node + ((corner >> 1) & 1), z.node + (corner >> 2)});
    };
    bool touched = false;
    for (std::int64_t corner = 0; corner < 8 && !touched; ++corner) {
        touched = edited(corner);
    }
    if (!touched) {
        // Склоны холмов не круче 20 градусов: по прямой до них чуть ближе, чем по вертикали.
        const double gap = point.y - natural_surface(point.x, point.z);
        return gap * 0.94;
    }
    double sum = 0;
    for (std::int64_t corner = 0; corner < 8; ++corner) {
        const std::int64_t dx = corner & 1;
        const std::int64_t dy = (corner >> 1) & 1;
        const std::int64_t dz = corner >> 2;
        const double weight = (dx != 0 ? x.share : 1 - x.share) *
                              (dy != 0 ? y.share : 1 - y.share) * (dz != 0 ? z.share : 1 - z.share);
        sum += weight * store_.field({x.node + dx, y.node + dy, z.node + dz});
    }
    return -sum / kDensityPerMetre;
}

Hit cast_ray(const SolidField& field, Vec3d origin, Vec3d direction, double reach) {
    constexpr double kSmallestStep = 0.04;
    double previous = 0;
    double travelled = 0;
    while (travelled <= reach) {
        const double gap = field.distance(origin + direction * travelled);
        if (gap <= 0) {
            for (int i = 0; i < 12; ++i) {
                const double middle = (previous + travelled) / 2;
                (field.distance(origin + direction * middle) > 0 ? previous : travelled) = middle;
            }
            const Vec3d position = origin + direction * travelled;
            return {true, position, field.outward(position)};
        }
        previous = travelled;
        travelled += std::max(gap * 0.8, kSmallestStep);
    }
    return {};
}

} // namespace builto::terrain
