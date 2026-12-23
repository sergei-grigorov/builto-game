#pragma once
#include "builto/generator.hpp"

#include <array>
#include <cstdint>
#include <memory>
#include <mutex>
#include <shared_mutex>
#include <unordered_map>
#include <unordered_set>
#include <vector>

namespace builto {

constexpr float VOX = 0.5F;
constexpr int CN = 32;
constexpr float CHUNK = VOX * CN;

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
    std::vector<float> pos, nrm, col, uv; // 3, 3, 4, 2 на вершину
    std::vector<std::int32_t> idx;
};

struct EditResult {
    std::array<float, M_COUNT> removed{}; // кубометры
    std::unordered_set<ChunkKey, KeyHash> chunks;
    float blocked = 0; // сколько не поддалось инструменту
};

struct Roof {
    bool found = false;
    float x = 0, y = 0, z = 0;
    float span = 0, limit = 0, thick = 0, floor = 0;
    Mat mat = M_AIR;
};

struct WaterQuad {
    float x, z, level, depth;
};

/// Изменяемый мир поверх генератора. Правки хранятся кусками, чтение можно вести из рабочих
/// потоков.
class World {
public:
    explicit World(std::uint32_t seed) : gen_(seed) {}
    [[nodiscard]] const Generator& gen() const { return gen_; }

    [[nodiscard]] MeshData build_chunk(ChunkKey k) const;
    [[nodiscard]] MeshData build_far(float x0, float z0, float size, int res) const;
    [[nodiscard]] float density(float x, float y, float z) const;
    [[nodiscard]] Mat material(float x, float y, float z) const;
    /// Верх земли в столбце, если спускаться с высоты from.
    [[nodiscard]] float surface(float x, float z, float from) const;
    [[nodiscard]] float top(float x, float z) const;

    EditResult dig(Vec3 p, float r, float max_hard, float squash);
    EditResult pour(Vec3 p, float volume, Mat m);
    EditResult pack(Vec3 p, float r);
    EditResult paint(Vec3 p, float r, Mat m);
    [[nodiscard]] Roof roof(Vec3 p) const;

    [[nodiscard]] float water_level(float x, float z) const; // -1000, если сухо
    std::vector<ChunkKey> flood(float x, float z, float r);
    [[nodiscard]] std::vector<WaterQuad> water_tile(std::int32_t cx, std::int32_t cz) const;

    /// Трава на плитке 16 м: по 16 чисел на пучок (матрица 3x4 и цвет), сразу для MultiMesh.
    [[nodiscard]] std::vector<float> grass(std::int32_t cx, std::int32_t cz, int count) const;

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
    static std::size_t at(int x, int y, int z) {
        return static_cast<std::size_t>((y * CN + z) * CN + x);
    }
    static std::int8_t pack_d(float d);
    Edit& touch(ChunkKey k);
    [[nodiscard]] const Edit* find(ChunkKey k) const;
    [[nodiscard]] float point_d(std::int32_t ix, std::int32_t iy, std::int32_t iz) const;
    [[nodiscard]] Mat point_m(std::int32_t ix, std::int32_t iy, std::int32_t iz) const;
    void set_point(std::int32_t ix, std::int32_t iy, std::int32_t iz, float d, Mat m,
                   EditResult& r);
    void settle(std::int32_t ix, std::int32_t iz, std::int32_t iy0, std::int32_t iy1,
                EditResult& r);
    [[nodiscard]] float surface_nl(float x, float z, float from) const;
    [[nodiscard]] float level_nl(std::int32_t cx, std::int32_t cz) const;

    Generator gen_;
    mutable std::shared_mutex mutex_;
    std::unordered_map<ChunkKey, std::unique_ptr<Edit>, KeyHash> edits_;
    std::unordered_map<ChunkKey, float, KeyHash> wet_;
};

} // namespace builto
