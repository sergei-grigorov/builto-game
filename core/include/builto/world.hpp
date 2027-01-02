#pragma once
#include "builto/generator.hpp"

#include <array>
#include <atomic>
#include <cstdint>
#include <memory>
#include <mutex>
#include <shared_mutex>
#include <thread>
#include <unordered_map>
#include <unordered_set>
#include <vector>

namespace builto {

/// Замок «читают многие, меняет один», где меняющий не ждёт вечно. Обычный пускает новых читателей,
/// пока хоть один внутри: рабочие потоки перебирают столбцы без остановки, и главный поток,
/// которому надо копнуть или покрасить землю, стоял бы целые кадры.
class Turnstile {
public:
    void lock() {
        waiting_.fetch_add(1);
        gate_.lock();
        waiting_.fetch_sub(1);
    }
    void unlock() { gate_.unlock(); }
    void lock_shared() {
        // Кто уже читает, вложенного чтения не ждёт: иначе он и меняющий встали бы друг против
        // друга.
        if (inside_ == 0)
            while (waiting_.load() > 0)
                std::this_thread::yield();
        gate_.lock_shared();
        ++inside_;
    }
    void unlock_shared() {
        --inside_;
        gate_.unlock_shared();
    }

private:
    std::shared_mutex gate_;
    std::atomic<int> waiting_{0};
    static inline thread_local int inside_ = 0;
};

constexpr float VOX = 0.5F;
constexpr int CN = 32;
constexpr int HN = CN / 2; // часть перекопанного куска
constexpr float CHUNK = VOX * CN;
constexpr int LAWN = 64; // точек карты дёрна на сторону плитки
constexpr float LAWN_REACH = 1.2F; // метров в единице карты дёрна

struct Vec3 {
    float x = 0, y = 0, z = 0;
};
struct ChunkKey {
    std::int32_t x, y, z;
    bool operator==(const ChunkKey&) const = default;
};
struct KeyHash {
    std::size_t operator()(const ChunkKey& k) const {
        return static_cast<std::size_t>(k.x) * 73856093U ^
               static_cast<std::size_t>(k.y) * 19349663U ^
               static_cast<std::size_t>(k.z) * 83492791U;
    }
};

struct MeshData {
    /// 3, 3, 4, 2, 2 на вершину. col - оттенок к рисунку (0,5 - как нарисовано), uv - трава и
    /// твёрдость, uv2 - песок и рыхлость.
    std::vector<float> pos, nrm, col, uv, uv2;
    std::vector<std::uint8_t> turf; // оттенок травы, по 4 на вершину
    std::vector<std::int32_t> idx;
};

struct EditResult {
    std::array<float, M_COUNT> removed{};         // кубометры
    std::unordered_set<ChunkKey, KeyHash> chunks; // где менялись точки
    std::unordered_set<ChunkKey, KeyHash> parts; // какие части 8 м построить заново
    float blocked = 0; // сколько не поддалось инструменту
    float cut = 0;     // сколько срезал сам удар, без того, что осыпалось с краёв
};

struct Roof {
    bool found = false;
    float x = 0, y = 0, z = 0;
    float span = 0, limit = 0, thick = 0, floor = 0;
    Mat mat = M_AIR;
};

/// Клетка воды: угол, уровень, размер и глубина в четырёх углах (меньше нуля - суша).
struct WaterQuad {
    float x, z, level, size;
    std::array<float, 4> depth;
    std::array<float, 4> shore; // метров до кромки воды
};

/// Изменяемый мир поверх генератора. Правки хранятся кусками, чтение можно вести из рабочих
/// потоков.
class World {
public:
    explicit World(std::uint32_t seed, int version = 6) : gen_(seed, version) {}
    [[nodiscard]] const Generator& gen() const { return gen_; }

    /// Нетронутый кусок 16 м одной сеткой.
    [[nodiscard]] MeshData build_chunk(ChunkKey k) const;
    /// Кусок, в котором копали, состоит из восьми частей по 8 м: правка перестраивает только свои.
    [[nodiscard]] bool split(ChunkKey k) const;
    [[nodiscard]] MeshData build_part(ChunkKey k) const;
    [[nodiscard]] MeshData build_far(float x0, float z0, float size, int res) const;
    [[nodiscard]] float density(float x, float y, float z) const;
    /// Много проб плотности рядом: столбцы и точки решётки внутри короба считаются по разу. Числа
    /// те же, что у density.
    class Probe {
    public:
        Probe(const World& w, Vec3 lo, Vec3 hi);
        [[nodiscard]] float density(float x, float y, float z);

    private:
        [[nodiscard]] float point(std::int32_t ix, std::int32_t iy, std::int32_t iz);
        const World& w_;
        std::array<std::int32_t, 3> lo_{}, n_{}; // угол короба и точек по осям
        std::vector<Column> columns_;
        std::vector<std::uint8_t> known_;
        std::vector<float> points_; // не число - ещё не считали
    };
    [[nodiscard]] Mat material(float x, float y, float z) const;
    /// Верх земли в столбце, если спускаться с высоты from.
    [[nodiscard]] float surface(float x, float z, float from) const;
    [[nodiscard]] float top(float x, float z) const;
    /// Высота рельефа без правок: то же, что gen().height, но повторный вопрос даром.
    [[nodiscard]] float height(float x, float z) const;
    /// Пусто ли под этим местом где-то между метром и deep: вход в пещеру, тонкий свод или яма.
    [[nodiscard]] bool hollow(float x, float z, float deep) const;

    EditResult dig(Vec3 p, float r, float max_hard, float squash);
    /// Неглубокая ямка, где сидел валун или пень: дальше r от середины земля и дёрн прежние.
    EditResult dent(Vec3 p, float r, float deep);
    EditResult pour(Vec3 p, float volume, Mat m);
    EditResult pack(Vec3 p, float r);
    EditResult paint(Vec3 p, float r, Mat m);
    [[nodiscard]] Roof roof(Vec3 p) const;

    [[nodiscard]] float water_level(float x, float z) const; // -1000, если сухо
    std::vector<ChunkKey> flood(float x, float z, float r);
    [[nodiscard]] std::vector<WaterQuad> water_tile(std::int32_t cx, std::int32_t cz) const;

    /// Трава на плитке 16 м: по 16 чисел на пучок (матрица 3x4 и цвет), сразу для MultiMesh.
    [[nodiscard]] std::vector<float> grass(std::int32_t cx, std::int32_t cz, int count) const;

    /// Дороги и тропы поверх земли: по пять чисел на отрезок (x0, z0, x1, z1, полуширина). Это не
    /// правка мира: рисунок считается на лету и в сохранение не попадает. id - чьи это дороги.
    void set_roads(int id, const std::vector<float>& v);
    /// Дорога ли здесь: 0 - нет, 0,5 - самый край, 1 - середина.
    [[nodiscard]] float road(float x, float z) const;
    /// Мешает ли это на дороге. Растению хватает середины, а валун в полтора метра с обочины
    /// закрывал полдороги.
    [[nodiscard]] bool on_road(const Scatter& s) const;
    /// Камни на дорогах плитки земли: по 16 чисел на камень, как у травы (место и оттенок).
    [[nodiscard]] std::vector<float> cobbles(std::int32_t cx, std::int32_t cz) const;
    /// Карта дёрна плитки: LAWN x LAWN пар байт - насколько здесь трава (край на половине, до него
    /// LAWN_REACH метров на единицу) и
    /// высота уступа (0 - карты нет, 127 - ровно, 255 - полный).
    [[nodiscard]] std::vector<std::uint8_t> lawn(std::int32_t cx, std::int32_t cz) const;
    /// Дёрн, свисающий круглым валиком над краями ям этой плитки. Места - от угла плитки, высота
    /// мировая.
    [[nodiscard]] MeshData rims(std::int32_t cx, std::int32_t cz) const;
    /// Мягкий вид: края дорог плавные, камни на них кладут моделями, а не рисуют на земле.
    void set_soft(bool on) { soft_ = on; }
    [[nodiscard]] bool soft() const { return soft_; }

    [[nodiscard]] std::vector<ChunkKey> edited() const;
    [[nodiscard]] std::vector<std::uint8_t> save_chunk(ChunkKey k) const;
    void load_chunk(ChunkKey k, const std::uint8_t* data, std::size_t size);
    [[nodiscard]] std::vector<float> save_water() const;
    void load_water(const std::vector<float>& v);

private:
    struct Edit {
        std::array<std::int8_t, CN * CN * CN> d;
        std::array<std::uint8_t, CN * CN * CN> m;
    };
    static constexpr float QD = 24.0F;
    static constexpr std::uint8_t NATURAL = 255; // точку не трогали
    static std::size_t at(int x, int y, int z) {
        return static_cast<std::size_t>((y * CN + z) * CN + x);
    }
    static std::int8_t pack_d(float d);
    Edit& touch(ChunkKey k);
    [[nodiscard]] const Edit* find(ChunkKey k) const;
    [[nodiscard]] float point_d(std::int32_t ix, std::int32_t iy, std::int32_t iz,
                                const Column* c = nullptr) const;
    /// Насколько нетронутая земля выше расчётной высоты: у гор её ломает шум.
    [[nodiscard]] float rough(std::int32_t ix, std::int32_t iz, const Column& c) const;
    /// Меняли ли землю в этом столбике у поверхности h.
    [[nodiscard]] bool edited(std::int32_t ix, std::int32_t iz, float h) const;
    [[nodiscard]] Mat point_m(std::int32_t ix, std::int32_t iy, std::int32_t iz,
                              const Column* c = nullptr) const;
    void set_point(std::int32_t ix, std::int32_t iy, std::int32_t iz, float d, Mat m,
                   EditResult& r);
    void crumble(ChunkKey lo, ChunkKey hi, EditResult& out);
    void spread(std::int32_t ix, std::int32_t iy, std::int32_t iz, EditResult* r);
    [[nodiscard]] bool split_nl(ChunkKey c) const;
    void settle(std::int32_t ix, std::int32_t iz, std::int32_t iy0, std::int32_t iy1,
                EditResult& r);
    /// Из чего сложена точка поверхности: доли пород вокруг неё и их общий цвет.
    struct Mix {
        float turf = 0, mud = 0, sand = 0, snow = 0, heap = 0, hard = 0, crystal = 0, vein = 0;
        float all = 0, soil_w = 0;
        float shore = 0; // сколько из песка лежит тут от века: у моря на нём растёт дёрн
        Rgb soil{}, rock{};
        bool natural = true;
        void add(Mat m, float w);
    };
    [[nodiscard]] float road_gap(float x, float z) const;
    void clods(std::int32_t cx, std::int32_t cz, std::vector<float>& out) const;
    void pebbles(std::int32_t cx, std::int32_t cz, std::vector<float>& out) const;
    bool pits(std::int32_t cx, std::int32_t cz, std::vector<float>& kept, std::vector<float>& drop,
              std::vector<float>* grit = nullptr, std::vector<float>* fresh = nullptr,
              std::vector<float>* mold = nullptr) const;
    [[nodiscard]] float road_share(float x, float z) const;
    /// Лежит ли здесь дёрн или снег на нетронутой земле: 0,5 - край, у скал, пляжей и круч -
    /// меньше.
    [[nodiscard]] float cover(float x, float z, const Column& c, float slope) const;
    /// level - высота нетронутой земли точно над этим местом: c - столбик рядом, до четверти метра
    /// в стороне.
    void look(MeshData& out, const Mix& q, const Column& c, float x, float y, float z, float ny,
              float level) const;
    void mesh_fine(MeshData& out, ChunkKey part) const;
    [[nodiscard]] MeshData mesh_plain(ChunkKey corner, int n) const;
    [[nodiscard]] float surface_nl(float x, float z, float from) const;
    [[nodiscard]] float down(std::int32_t ix, std::int32_t iz, std::int32_t from,
                             const Column& c) const;
    struct Seen; // память потока о том, что он недавно спрашивал
    [[nodiscard]] Seen& seen() const;
    [[nodiscard]] Column column_seen(float x, float z) const;
    [[nodiscard]] float ground_seen(std::int32_t ix, std::int32_t iz, std::int32_t iy) const;
    [[nodiscard]] static std::uint64_t next_serial();
    [[nodiscard]] float level_nl(std::int32_t cx, std::int32_t cz) const;

    Generator gen_;
    mutable Turnstile mutex_;
    struct Road {
        float x0, z0, x1, z1, w;
        int id;
    };
    static constexpr float ROAD_CELL = 16.0F;
    mutable Turnstile road_mutex_;
    std::atomic<bool> has_roads_{false};
    std::atomic<bool> soft_{false};
    std::unordered_map<std::int64_t, std::vector<Road>> roads_; // по клеткам 16 м
    std::unordered_map<ChunkKey, std::unique_ptr<Edit>, KeyHash> edits_;
    std::unordered_set<ChunkKey, KeyHash> fine_; // части 8 м, построенные мелкой сеткой
    std::unordered_map<ChunkKey, float, KeyHash> wet_;
    std::uint64_t serial_ = next_serial(); // у каждого мира свой: память потока не спутает их
    std::atomic<std::uint64_t> stamp_{0}; // растёт с каждой правкой земли и воды
};

} // namespace builto
