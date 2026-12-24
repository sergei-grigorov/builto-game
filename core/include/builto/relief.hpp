#pragma once
#include "builto/world.hpp"

namespace builto {

/// Что вдавлено в землю: подошва дома, ствол, валун, столб. Середина, ось x, полразмера, верх и
/// низ; round - радиус круглого (полразмера тогда ноль), k - во сколько раз валик меньше, чем у
/// дома.
struct Wall {
    float x = 0, z = 0, ax = 1, az = 0, hx = 0, hz = 0, top = 0, bottom = 0, round = 0, k = 1;
};

/// На сколько частей делить сторону треугольника: у камня, у прочей земли и у самой стены (0 - не
/// брать).
struct Fine {
    int hard = 4, soft = 3, rim = 8;
};

struct Relief {
    MeshData mesh;
    std::vector<std::uint8_t> nook; // по 4 на вершину; первое - насколько близко складка у стены
};

/// Мелкая сетка земли у самых ног: по ней шейдер поднимает булыжники, комья и бугры по-настоящему.
/// Берутся треугольники с серединой в ящике [lo, hi); origin - где в мире стоит начало сетки.
/// У стен и стволов земля поднята валиком и круглой кромкой заворачивается вниз, будто дом вдавили
/// в глину.
[[nodiscard]] Relief relief(const MeshData& m, Vec3 lo, Vec3 hi, Fine fine, Vec3 origin = {},
                            const std::vector<Wall>& walls = {});

/// В каких кубах со стороной cell у этой сетки есть треугольники.
[[nodiscard]] std::vector<ChunkKey> ground_cells(const MeshData& m, float cell);

} // namespace builto
