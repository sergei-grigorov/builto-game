#pragma once
#include "builto/noise.hpp"

#include <array>
#include <cmath>
#include <cstdint>
#include <vector>

namespace builto {

/// Из чего сложена земля. Порядок менять нельзя: номера лежат в сохранениях.
enum Mat : std::uint8_t {
    M_AIR,
    M_TURF,
    M_DIRT,
    M_SAND,
    M_CLAY,
    M_GRAVEL,
    M_STONE,
    M_SNOW,
    M_COAL,
    M_COPPER,
    M_TIN,
    M_IRON,
    M_GOLD,
    M_SULFUR,
    M_SALTPETER,
    M_BASALT,
    M_LIMESTONE,
    M_ICE,
    M_TILLED,
    M_MUD,
    M_BEDROCK,
    M_PACKED,
    M_CRYSTAL,
    M_LOOSE, // насыпная земля: та же почва, но рыхлая
    M_COUNT
};
enum Biome : std::uint8_t {
    B_OCEAN,
    B_BEACH,
    B_MEADOW,
    B_FOREST,
    B_TAIGA,
    B_TUNDRA,
    B_DESERT,
    B_SAVANNA,
    B_JUNGLE,
    B_MOUNTAIN,
    B_SWAMP,
    B_COUNT
};

constexpr float LAVA_LEVEL = -44.0F;
constexpr float WORLD_BOTTOM = -62.0F;

struct Column {
    float height = 0;
    float temp = 0;     // -1 холод .. 1 жара
    float moist = 0;    // -1 сушь .. 1 сырость
    float rock = 0;     // 0..1 - насколько это горы
    float river = 0;    // 0..1
    float table = 0;    // уровень грунтовых вод
    float lava = -1000; // уровень лавы в кратере
    bool salt = false; // вода здесь морская; в реках, озёрах и болотах - пресная
    Biome biome = B_MEADOW;
};

struct Rgb {
    float r, g, b;
};

/// Предмет природы на поверхности: дерево, куст, камень, растение.
struct Scatter {
    float x, y, z, scale, angle, tint;
    std::int32_t kind;
    std::uint32_t id;
};

/// Всё, что известно о мире из одного сида. Состояния нет - можно звать из любых потоков.
class Generator {
public:
    /// version - правила мира, старым мирам нужны старые: 1 - как в 1.0, 2 - пологие песчаные
    /// берега, 3 - материки, океаны, острова и реки от моря до моря, 4 - берег реки сходит к воде
    /// песчаной полосой, 5 - холмы отступают от моря и рек, у воды прибрежная равнина.
    explicit Generator(std::uint32_t seed, int version = 6);
    [[nodiscard]] std::uint32_t seed() const { return seed_; }
    [[nodiscard]] int version() const { return version_; }
    [[nodiscard]] Column column(float x, float z) const;
    [[nodiscard]] float height(float x, float z) const { return column(x, z).height; }
    /// Плотность: больше нуля - земля, меньше - воздух. Примерно расстояние до поверхности в
    /// метрах.
    /// Устье пещеры: земля здесь провалилась ниже своей высоты без лопаты. step - шаг точек породы:
    /// провал есть, если пуста самая верхняя из них, иначе корка тоньше шага числилась бы целой, а
    /// в сетке там дыра.
    [[nodiscard]] bool mouth(float x, float z, const Column& c, float step) const;
    /// Бывают ли устья на этом квадрате. Дёшево: почти везде их нет.
    [[nodiscard]] bool mouths(float x, float z, float size) const;
    /// Бывают ли здесь пустоты ближе depth к траве.
    [[nodiscard]] bool shallow(float x, float z, float depth) const;
    [[nodiscard]] float density(float x, float y, float z, const Column& c) const;
    /// Столбец породы сверху донизу: что не зависит от высоты, посчитано один раз.
    class Shaft {
    public:
        Shaft(const Generator& g, float x, float z, const Column& c);
        [[nodiscard]] float density(float y);
        [[nodiscard]] float cave(float y);

    private:
        static constexpr float CRUST = 1.0F; // тоньше этого корка над сводом не держится
        [[nodiscard]] float hollow(float y);
        float height_, rock_, roof_;
        bool crumbly_;
        float floor_, under_ = NAN;
        NoiseLine rough_, tube_, bend_, hall_;
    };
    [[nodiscard]] Mat material(float x, float y, float z, const Column& c) const;
    /// Насколько здесь песчаный берег, 0..1; меняется плавно, граница - на 0,5.
    [[nodiscard]] float beach(float x, float z, const Column& c) const;
    [[nodiscard]] float shore(float x, float z,
                              const Column& c) const; // то же поле до уборки клочков
    [[nodiscard]] static float cliff(const Column& c, float slope);
    [[nodiscard]] Rgb rock_color(float x, float z, const Column& c) const;
    /// Цвет травы (в пустыне - песка) без берега и скал.
    [[nodiscard]] Rgb grass_color(float x, float z, const Column& c) const;
    [[nodiscard]] Rgb ground_color(float x, float z, const Column& c, float slope) const;
    [[nodiscard]] std::vector<Scatter> scatter(std::int32_t cx, std::int32_t cz, float size) const;
    /// Докуда от середины лежит валун обычного размера, м; у прочего - ноль.
    [[nodiscard]] static float girth(std::int32_t kind);
    /// Лес на горизонте: места, где издали видна роща. kind: 0 листва, 1 хвоя, 2 джунгли, 3
    /// одиночное.
    [[nodiscard]] std::vector<Scatter> groves(std::int32_t cx, std::int32_t cz, float size) const;

    /// Расстояние до середины ближайшей реки и её полуширина, м.
    [[nodiscard]] float river_at(float x, float z, float& half) const;

private:
    [[nodiscard]] float cave(float x, float y, float z, const Column& c) const;
    [[nodiscard]] float gate(float x, float z) const;
    [[nodiscard]] float stream(float x, float z, int family) const;
    [[nodiscard]] float land(float x, float z, float wx, float wz) const;
    std::uint32_t seed_;
    int version_;
    float angle_ = 0, ca_ = 1, sa_ = 0, shift_a_ = 0, shift_b_ = 0;
};

[[nodiscard]] Rgb material_color(Mat m);
[[nodiscard]] float material_hardness(Mat m); // 0 - рыхлое .. 1 - железная руда
[[nodiscard]] float material_span(Mat m); // какой пролёт держит свод без опор, м

} // namespace builto
