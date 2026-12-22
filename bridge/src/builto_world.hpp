#pragma once

#include "builto/meshing/tile_mesher.hpp"
#include "builto/terrain/solid_field.hpp"
#include "builto/terrain/tile_streamer.hpp"
#include "builto/worldgen/hills_generator.hpp"

#include <godot_cpp/classes/material.hpp>
#include <godot_cpp/classes/node3d.hpp>
#include <godot_cpp/variant/dictionary.hpp>
#include <godot_cpp/variant/string.hpp>
#include <godot_cpp/variant/vector3.hpp>

#include <cstdint>
#include <map>
#include <memory>
#include <vector>

namespace builto::bridge {

/// Мир на экране: ведёт подгрузку земли за игроком и отдаёт готовые куски движку.
/// Земля строится в фоновых потоках, главный тратит на неё не больше отведённого времени.
class BuiltoWorld final : public godot::Node3D {
    GDCLASS(BuiltoWorld, godot::Node3D)

public:
    BuiltoWorld() = default;
    ~BuiltoWorld() override;

    /// Открыть мир. Прежний, если был, закрывается.
    void start(int64_t seed);
    void stop();

    void set_material(const godot::Ref<godot::Material>& material);
    [[nodiscard]] godot::Ref<godot::Material> get_material() const { return material_; }

    /// Где игрок: вокруг этой точки держится земля.
    void set_viewer(const godot::Vector3& position);

    /// Вся земля вокруг игрока построена и показана.
    [[nodiscard]] bool is_settled() const;
    [[nodiscard]] double get_surface_height(double x, double z) const;
    [[nodiscard]] godot::String get_fingerprint() const;
    [[nodiscard]] godot::Dictionary get_stats() const;

    /// Земля для персонажа. Пусто, пока мир не открыт.
    [[nodiscard]] const terrain::SolidField* field() const { return field_.get(); }

    void _process(double delta) override;
    void _exit_tree() override;

protected:
    static void _bind_methods();

private:
    struct Job;

    struct Visual {
        godot::RID mesh;
        godot::RID instance;
        int64_t triangles = 0;
    };

    void collect_finished();
    void launch_jobs();
    void apply_changes();
    void create_visual(const Job& job);
    static void free_visual(const Visual& visual);

    godot::Ref<godot::Material> material_;
    std::unique_ptr<worldgen::HillsGenerator> generator_;
    std::unique_ptr<terrain::HillsField> field_;
    terrain::TileStreamer streamer_;
    std::map<terrain::TileKey, Visual> visuals_;
    std::vector<std::unique_ptr<Job>> jobs_;
};

} // namespace builto::bridge
