#pragma once

#include "builto/terrain/solid_field.hpp"
#include "builto/terrain/tile_streamer.hpp"
#include "builto/world/world.hpp"

#include <godot_cpp/classes/material.hpp>
#include <godot_cpp/classes/node3d.hpp>
#include <godot_cpp/variant/dictionary.hpp>
#include <godot_cpp/variant/string.hpp>
#include <godot_cpp/variant/vector3.hpp>

#include <array>
#include <chrono>
#include <cstdint>
#include <map>
#include <memory>
#include <set>
#include <vector>

namespace builto::bridge {

/// Мир на экране: ведёт подгрузку земли за игроком и отдаёт готовые куски движку.
/// Земля строится в фоновых потоках, главный тратит на неё не больше отведённого времени.
class BuiltoWorld final : public godot::Node3D {
    GDCLASS(BuiltoWorld, godot::Node3D)

public:
    BuiltoWorld();
    ~BuiltoWorld() override;

    /// Открыть мир. Прежний, если был, закрывается.
    void start(int64_t seed);
    void stop();

    void set_material(const godot::Ref<godot::Material>& material) { set_skin(kGround, material); }
    [[nodiscard]] godot::Ref<godot::Material> get_material() const { return materials_[kGround]; }
    void set_turf_material(const godot::Ref<godot::Material>& material) {
        set_skin(kTurf, material);
    }
    [[nodiscard]] godot::Ref<godot::Material> get_turf_material() const {
        return materials_[kTurf];
    }
    void set_foot_material(const godot::Ref<godot::Material>& material) {
        set_skin(kFoot, material);
    }
    [[nodiscard]] godot::Ref<godot::Material> get_foot_material() const {
        return materials_[kFoot];
    }

    /// Где игрок: вокруг этой точки держится земля.
    void set_viewer(const godot::Vector3& position);

    /// Вся земля вокруг игрока построена и показана.
    [[nodiscard]] bool is_settled() const;
    [[nodiscard]] double get_surface_height(double x, double z) const;
    [[nodiscard]] godot::String get_fingerprint() const;
    [[nodiscard]] godot::Dictionary get_stats() const;

    /// Земля под взглядом: position, normal и loose. Пустой словарь, если до неё не достать.
    [[nodiscard]] godot::Dictionary aim(const godot::Vector3& origin,
                                        const godot::Vector3& direction, double reach) const;

    // Команды. Количество земли - в долях ячейки, FILL_PER_CUBIC_METRE на кубометр.
    /// Удар лопатой в землю под взглядом. Форму выбирает ядро: яма, проход или выемка.
    int64_t dig(const godot::Vector3& position, const godot::Vector3& normal,
                const godot::Vector3& direction, const godot::Vector3& feet);
    int64_t collect(const godot::Vector3& position, double radius, int64_t limit);
    int64_t pour(const godot::Vector3& from, const godot::Vector3& position,
                 const godot::Vector3& normal, int64_t amount);
    /// Приземление после прыжка. Вернёт, сколько ещё прыжков утрамбуют насыпь под ногами,
    /// или -1, если под ногами не насыпь.
    int64_t stomp(const godot::Vector3& feet);

    /// Земля для персонажа. Пусто, пока мир не открыт.
    [[nodiscard]] const terrain::SolidField* field() const {
        return world_ != nullptr ? &world_->field() : nullptr;
    }

    void _process(double delta) override;
    void _physics_process(double delta) override;
    void _exit_tree() override;

protected:
    static void _bind_methods();

private:
    struct Job;

    /// Части тайла со своей краской: земля, свисающий дёрн и подошвы куч.
    enum Skin : std::size_t { kGround, kTurf, kFoot, kSkinCount };

    struct Visual {
        godot::RID mesh;
        godot::RID instance;
        std::vector<Skin> skins; ///< Из каких частей собран, по порядку.
        int64_t triangles = 0;
        std::uint64_t serial = 0; ///< Номер задачи, которая построила этот кусок.
        std::chrono::steady_clock::time_point updated; ///< Когда менялась форма.
    };

    int64_t run(const commands::Command& command);
    void set_skin(Skin skin, const godot::Ref<godot::Material>& material);
    void paint_mesh(const Visual& visual) const;
    void fill_mesh(const Job& job, Visual& visual) const;
    void collect_finished();
    void launch_jobs();
    void launch(const terrain::TileKey& key, bool update);
    void apply_changes();
    void mark_stale();
    void announce_throws();
    [[nodiscard]] bool in_work(const terrain::TileKey& key) const;
    void create_visual(const Job& job);
    void update_visual(const Job& job);
    static void free_visual(const Visual& visual);

    std::array<godot::Ref<godot::Material>, kSkinCount> materials_;
    std::unique_ptr<world::World> world_;
    terrain::TileStreamer streamer_;
    std::map<terrain::TileKey, Visual> visuals_;
    std::vector<std::unique_ptr<Job>> jobs_;
    std::set<terrain::TileKey> stale_; ///< Земля изменилась, а кусок на экране ещё прежний.
    std::uint64_t next_serial_ = 1;
    double untold_time_ = 0; ///< Время, за которое мир ещё не сделал тик.
};

} // namespace builto::bridge
