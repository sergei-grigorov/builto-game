#pragma once

#include "builto/foundation/vec3.hpp"
#include "builto/worldgen/hills_generator.hpp"

namespace builto::terrain {

/// Земля глазами персонажа: как далеко до неё из любой точки.
class SolidField {
public:
    SolidField() = default;
    SolidField(const SolidField&) = delete;
    SolidField& operator=(const SolidField&) = delete;
    virtual ~SolidField() = default;

    /// Приблизительное расстояние до поверхности в метрах. Внутри земли отрицательное.
    [[nodiscard]] virtual double distance(Vec3d point) const noexcept = 0;
};

/// Нетронутые холмы: расстояние считается прямо из генератора.
class HillsField final : public SolidField {
public:
    explicit HillsField(const worldgen::HillsGenerator& generator) noexcept
        : generator_(generator) {}

    [[nodiscard]] double distance(Vec3d point) const noexcept override;

    /// Высота земли в точке, в метрах.
    [[nodiscard]] double surface(double x, double z) const noexcept;

private:
    worldgen::HillsGenerator generator_;
};

} // namespace builto::terrain
