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

/// Высоты карты валунов (альфа lumps.png), уже размытые до двух подробностей.
class Lumps {
public:
    Lumps() = default;
    Lumps(const std::vector<std::uint8_t>& height, int size);
    /// Высота 0..1 в точке карты (карта замкнута), lod - уровень размытия от 3 до 4.
    [[nodiscard]] float at(float u, float v, float lod) const;
    [[nodiscard]] bool empty() const { return fine_.empty(); }

private:
    std::vector<float> fine_, soft_;
    int n_ = 0;
};

/// Чем покрыт кусок земли: у каждого вида свой лёгкий шейдер, см. ground.gdshaderinc.
enum class Cover : std::uint8_t { turf, bare, edge, rock, rest };

/// Вид каждого треугольника. wide - на сколько шагов сетки отступить от края травы: круглому краю
/// дёрна и его тени нужен свой шейдер.
[[nodiscard]] std::vector<Cover> covers(const MeshData& m, int wide);

struct Relief {
    MeshData mesh;
    /// По 4 на вершину: насколько близко складка у стены; высота точки, 0..255 - от -25 до 25 см.
    std::vector<std::uint8_t> made;
    /// Те же вершины реже: поодаль и у самого края, где бугры почти сошли на нет.
    std::vector<std::int32_t> half, rare;
};

/// Мелкая сетка земли у самых ног: булыжники, комья и бугры на ней настоящие, шейдер лишь прячет их
/// с расстоянием. Берутся треугольники с серединой в ящике [lo, hi); origin - где в мире стоит
/// начало сетки. У стен и стволов земля поднята валиком и круглой кромкой заворачивается вниз,
/// будто дом вдавили в глину.
[[nodiscard]] Relief relief(const MeshData& m, Vec3 lo, Vec3 hi, Fine fine, Vec3 origin = {},
                            const std::vector<Wall>& walls = {}, const Lumps& lumps = {});

/// В каких кубах со стороной cell у этой сетки есть треугольники.
[[nodiscard]] std::vector<ChunkKey> ground_cells(const MeshData& m, float cell);

} // namespace builto
