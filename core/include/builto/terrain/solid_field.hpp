#pragma once

#include "builto/foundation/vec3.hpp"
#include "builto/terrain/terrain_store.hpp"

namespace builto::terrain {

/// Земля глазами персонажа и прицела.
class SolidField {
public:
    SolidField() = default;
    SolidField(const SolidField&) = delete;
    SolidField& operator=(const SolidField&) = delete;
    virtual ~SolidField() = default;

    /// Расстояние до поверхности в метрах, внутри земли отрицательное. Знак верен всегда,
    /// величина - вблизи поверхности. Вдали она может быть меньше настоящей, но не больше.
    [[nodiscard]] virtual double distance(Vec3d point) const = 0;

    /// Куда от земли наружу.
    [[nodiscard]] Vec3d outward(Vec3d point) const;
};

/// Земля мира вместе с изменениями.
class StoreField final : public SolidField {
public:
    explicit StoreField(const TerrainStore& store) : store_(store) {}

    [[nodiscard]] double distance(Vec3d point) const override;

    /// Высота нетронутой земли в точке, в метрах.
    [[nodiscard]] double natural_surface(double x, double z) const;

private:
    const TerrainStore& store_;
};

/// Куда попал взгляд.
struct Hit {
    bool found = false;
    Vec3d position;
    Vec3d normal{0, 1, 0};
};

/// Первая земля на луче не дальше reach метров. Направление - единичный вектор.
[[nodiscard]] Hit cast_ray(const SolidField& field, Vec3d origin, Vec3d direction, double reach);

} // namespace builto::terrain
