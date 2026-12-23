#pragma once

#include "builto/meshing/surface_nets.hpp"

#include <cstdint>
#include <vector>

namespace builto::meshing {

/// Лента вдоль края: у каждой вершины есть место вдоль ленты и поперёк неё, от 0 до 1.
struct Ribbon {
    Mesh mesh;
    std::vector<Vec2f> uv;

    void clear() noexcept {
        mesh.clear();
        uv.clear();
    }
};

/// Плоская карта участка: по ней проводится край. Значения стоят в узлах с шагом step, вокруг
/// участка запас в kMargin узлов, чтобы соседние тайлы провели край в одном месте.
struct RimMap {
    static constexpr int kMargin = 2;

    int cells = 0;
    float step = 0;
    std::vector<float> value; ///< Больше нуля - земля под дёрном цела.
    std::vector<float> height; ///< Высота нетронутой земли, в метрах от начала тайла.
    std::vector<float> bare; ///< Насколько трава засыпана, от 0 до 1.
    std::vector<float> dent; ///< На сколько земля здесь ниже нетронутой, в метрах, не больше нуля.

    void reset(int new_cells, float new_step);
    [[nodiscard]] std::size_t index(int x, int z) const noexcept {
        return static_cast<std::size_t>(x + kMargin) * static_cast<std::size_t>(side()) +
               static_cast<std::size_t>(z + kMargin);
    }
    [[nodiscard]] int side() const noexcept { return cells + 1 + 2 * kMargin; }
};

/// Проводит край ямы и строит вдоль него валик дёрна, который свисает на стенку. UV.y идёт поперёк:
/// до 0,3 верх с травой, дальше боковина, последняя десятая - тень на земле под дёрном.
class RimBuilder {
public:
    /// Дёрн, который переваливается через край и свисает со стенки.
    void build_turf(const RimMap& map, Vec2f origin, Ribbon& result);

private:
    struct Spot {
        Vec2f place;
        Vec2f outward;
        float along = 0; ///< Метров от начала линии.
        float height = 0;
        float rise = 0; ///< Подъём нетронутой земли наружу от края, на метр.
        float bare = 0;
        float dent = 0; ///< Вмятина там, где лента ложится на землю.
    };
    struct Line {
        std::vector<Spot> spots;
        bool closed = false;
    };
    /// Точка сечения ленты: сдвиг наружу, высота и доля ширины.
    struct Rib {
        float out;
        float up;
        float across;
    };

    void trace(const RimMap& map);
    void smooth(Line& line) const;
    void measure(const RimMap& map, Line& line) const;
    static void add_quads(std::size_t first, std::size_t count, std::size_t ribs, bool closed,
                          Mesh& mesh);

    std::vector<Line> lines_;
    std::vector<std::int32_t> next_;
};

} // namespace builto::meshing
