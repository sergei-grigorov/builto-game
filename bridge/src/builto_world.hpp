#pragma once
#include "builto/world.hpp"

#include <godot_cpp/classes/ref_counted.hpp>
#include <godot_cpp/variant/array.hpp>
#include <godot_cpp/variant/dictionary.hpp>
#include <memory>

namespace builto::bridge {

/// Мир для скриптов игры. Методы чтения можно звать из рабочих потоков.
class BuiltoWorld : public godot::RefCounted {
    GDCLASS(BuiltoWorld, godot::RefCounted)

public:
    void setup(int64_t seed, int version);
    [[nodiscard]] godot::Array build_chunk(godot::Vector3i key) const;
    [[nodiscard]] godot::Array build_part(godot::Vector3i key) const;
    [[nodiscard]] godot::Array ground_cells(const godot::Array& land, double cell) const;
    static void set_lumps(const godot::PackedByteArray& height, int size);
    [[nodiscard]] godot::Array relief(const godot::Array& land, const godot::Array& cells,
                                      double cell, godot::Vector3i fine, godot::Vector3 at,
                                      const godot::PackedFloat32Array& walls) const;
    [[nodiscard]] bool split(godot::Vector3i key) const;
    [[nodiscard]] godot::Array build_far(double x, double z, double size, int res) const;
    [[nodiscard]] godot::Dictionary column(double x, double z) const;
    [[nodiscard]] double height(double x, double z) const;
    [[nodiscard]] int biome(double x, double z) const;
    [[nodiscard]] godot::Color color(double x, double z) const;
    [[nodiscard]] double density(godot::Vector3 p) const;
    [[nodiscard]] godot::Array land_cover(godot::Vector3 org, const godot::Array& land, double sink,
                                          double firm) const;
    [[nodiscard]] int material(godot::Vector3 p) const;
    [[nodiscard]] double surface(double x, double z, double from) const;
    [[nodiscard]] double top(double x, double z) const;
    [[nodiscard]] bool hollow(double x, double z, double deep) const;
    godot::Dictionary dent(godot::Vector3 p, double r, double deep);
    godot::Dictionary dig(godot::Vector3 p, double r, double max_hard, double squash);
    godot::Dictionary pour(godot::Vector3 p, double volume, int mat);
    godot::Dictionary pack(godot::Vector3 p, double r);
    godot::Dictionary paint(godot::Vector3 p, double r, int mat);
    void set_roads(int id, const godot::PackedFloat32Array& data);
    [[nodiscard]] double road(double x, double z) const;
    void set_soft(bool on);
    [[nodiscard]] godot::PackedFloat32Array cobbles(int cx, int cz) const;
    [[nodiscard]] godot::PackedByteArray lawn(int cx, int cz) const;
    [[nodiscard]] godot::Array rims(int cx, int cz) const;
    [[nodiscard]] godot::Dictionary roof(godot::Vector3 p) const;
    [[nodiscard]] double water_level(double x, double z) const;
    godot::Array flood(double x, double z, double r);
    [[nodiscard]] godot::PackedFloat32Array water_tile(int cx, int cz) const;
    [[nodiscard]] godot::PackedFloat32Array scatter(int cx, int cz, double size) const;
    [[nodiscard]] godot::PackedFloat32Array groves(int cx, int cz, double size) const;
    [[nodiscard]] godot::PackedByteArray render_map(double x, double z, double meters_per_pixel,
                                                    int size) const;
    [[nodiscard]] godot::PackedFloat32Array grass(int cx, int cz, int count) const;
    [[nodiscard]] godot::Array edited() const;
    [[nodiscard]] godot::PackedByteArray save_chunk(godot::Vector3i key) const;
    void load_chunk(godot::Vector3i key, const godot::PackedByteArray& data);
    [[nodiscard]] godot::PackedFloat32Array save_water() const;
    void load_water(const godot::PackedFloat32Array& data);
    [[nodiscard]] static godot::Color material_color(int m);
    [[nodiscard]] static double material_hardness(int m);

protected:
    static void _bind_methods();

private:
    std::unique_ptr<World> world_;
};

} // namespace builto::bridge
