#include "builto_world.hpp"

#include "builto/meshing/tile_mesher.hpp"
#include "builto/tools/spade.hpp"

#include <godot_cpp/classes/rendering_server.hpp>
#include <godot_cpp/classes/worker_thread_pool.hpp>
#include <godot_cpp/classes/world3d.hpp>
#include <godot_cpp/core/class_db.hpp>
#include <godot_cpp/variant/packed_color_array.hpp>
#include <godot_cpp/variant/packed_int32_array.hpp>
#include <godot_cpp/variant/packed_vector2_array.hpp>
#include <godot_cpp/variant/packed_vector3_array.hpp>

#include <algorithm>
#include <chrono>
#include <cmath>
#include <cstring>
#include <optional>
#include <utility>

namespace builto::bridge {
namespace {

using Clock = std::chrono::steady_clock;

/// Сколько тайлов строится одновременно.
constexpr std::size_t kMaxJobs = 6;
/// Сверх этого - места для изменённой земли: удар лопатой не ждёт, пока достроится горизонт.
constexpr std::size_t kMaxUpdates = 4;
/// Время главного потока на передачу готовой земли движку за один кадр.
constexpr std::chrono::microseconds kUploadBudget{2000};
/// Пока куча оседает, кусок на экране меняется не чаще этого. Первый удар виден сразу.
constexpr std::chrono::milliseconds kUpdateInterval{60};

godot::RenderingServer* renderer() {
    return godot::RenderingServer::get_singleton();
}

float to_metres(Coord value) {
    return static_cast<float>(static_cast<double>(value) / static_cast<double>(kUnitsPerMetre));
}

Coord to_coord(double value) {
    return static_cast<Coord>(std::floor(value * static_cast<double>(kUnitsPerMetre)));
}

terrain::Point to_point(const godot::Vector3& position) {
    return {to_coord(static_cast<double>(position.x)), to_coord(static_cast<double>(position.y)),
            to_coord(static_cast<double>(position.z))};
}

Vec3d to_core(const godot::Vector3& v) {
    return {static_cast<double>(v.x), static_cast<double>(v.y), static_cast<double>(v.z)};
}

godot::Vector3 to_godot(Vec3d v) {
    return {static_cast<real_t>(v.x), static_cast<real_t>(v.y), static_cast<real_t>(v.z)};
}

/// Глубина до 4 метров, рыхлая и утрамбованная земля - в красном, зелёном и синем: их читает
/// шейдер земли.
godot::PackedColorArray pack(const std::vector<meshing::Paint>& paint) {
    constexpr float kDeepest = 4.0F;
    godot::PackedColorArray packed;
    packed.resize(static_cast<int64_t>(paint.size()));
    godot::Color* target = packed.ptrw();
    for (const meshing::Paint& p : paint) {
        *target++ = godot::Color(std::clamp(p.depth / kDeepest, 0.0F, 1.0F), p.loose, p.made, p.sky);
    }
    return packed;
}

godot::PackedVector3Array pack(const std::vector<Vec3f>& source) {
    static_assert(sizeof(godot::Vector3) == sizeof(Vec3f));
    godot::PackedVector3Array packed;
    packed.resize(static_cast<int64_t>(source.size()));
    std::memcpy(static_cast<void*>(packed.ptrw()), source.data(), source.size() * sizeof(Vec3f));
    return packed;
}

godot::PackedInt32Array pack(const std::vector<std::uint32_t>& source) {
    godot::PackedInt32Array packed;
    packed.resize(static_cast<int64_t>(source.size()));
    std::memcpy(packed.ptrw(), source.data(), source.size() * sizeof(std::uint32_t));
    return packed;
}

godot::Array pack(const meshing::Mesh& mesh) {
    godot::Array surface;
    surface.resize(godot::RenderingServer::ARRAY_MAX);
    surface[godot::RenderingServer::ARRAY_VERTEX] = pack(mesh.positions);
    surface[godot::RenderingServer::ARRAY_NORMAL] = pack(mesh.normals);
    surface[godot::RenderingServer::ARRAY_INDEX] = pack(mesh.indices);
    return surface;
}

godot::Array pack(const meshing::Ribbon& ribbon) {
    if (ribbon.mesh.indices.empty()) {
        return {};
    }
    godot::Array surface = pack(ribbon.mesh);
    static_assert(sizeof(godot::Vector2) == sizeof(Vec2f));
    godot::PackedVector2Array places;
    places.resize(static_cast<int64_t>(ribbon.uv.size()));
    std::memcpy(static_cast<void*>(places.ptrw()), ribbon.uv.data(),
                ribbon.uv.size() * sizeof(Vec2f));
    surface[godot::RenderingServer::ARRAY_TEX_UV] = places;
    return surface;
}

} // namespace

/// Задача на один тайл. Пока она в работе, поля трогает только фоновый поток.
struct BuiltoWorld::Job {
    terrain::TileKey key;
    terrain::TerrainSnapshot snapshot;
    bool update = false; ///< Кусок уже на экране, меняется только его форма.
    std::uint64_t serial = 0;
    int64_t task = 0;

    std::array<godot::Array, kSkinCount> surfaces; ///< Пустая - значит, такой части нет.
    godot::Vector3 origin;
    int64_t triangles = 0;

    Job(const terrain::TileKey& tile, terrain::TerrainSnapshot source, bool is_update)
        : key(tile), snapshot(std::move(source)), update(is_update) {}

    static void run(void* data) {
        // Рабочая память своя у каждого потока и живёт между задачами.
        thread_local meshing::TileMesher mesher;
        thread_local meshing::TileMesh tile;
        Job& job = *static_cast<Job*>(data);
        mesher.build(job.snapshot, job.key, tile);

        job.surfaces[kGround] = pack(tile.mesh);
        job.surfaces[kGround][godot::RenderingServer::ARRAY_COLOR] = pack(tile.paint);
        job.surfaces[kTurf] = pack(tile.turf);
        job.surfaces[kFoot] = pack(tile.foot);
        job.origin = {to_metres(tile.origin_x), to_metres(tile.origin_y), to_metres(tile.origin_z)};
        job.triangles = static_cast<int64_t>((tile.mesh.indices.size() +
                                              tile.turf.mesh.indices.size() +
                                              tile.foot.mesh.indices.size()) /
                                             3);
    }
};

BuiltoWorld::BuiltoWorld() = default;

BuiltoWorld::~BuiltoWorld() {
    stop();
}

void BuiltoWorld::start(int64_t seed) {
    stop();
    world_ = std::make_unique<world::World>(static_cast<std::uint64_t>(seed));
    untold_time_ = 0;
}

void BuiltoWorld::stop() {
    for (const std::unique_ptr<Job>& job : jobs_) {
        godot::WorkerThreadPool::get_singleton()->wait_for_task_completion(job->task);
    }
    jobs_.clear();
    for (const auto& [key, visual] : visuals_) {
        free_visual(visual);
    }
    visuals_.clear();
    streamer_ = {};
    stale_.clear();
    world_.reset();
}

void BuiltoWorld::_exit_tree() {
    stop();
}

void BuiltoWorld::set_skin(Skin skin, const godot::Ref<godot::Material>& material) {
    materials_[skin] = material;
    for (const auto& [key, visual] : visuals_) {
        paint_mesh(visual);
    }
}

void BuiltoWorld::paint_mesh(const Visual& visual) const {
    for (std::size_t i = 0; i < visual.skins.size(); ++i) {
        const godot::Ref<godot::Material>& material = materials_[visual.skins[i]];
        renderer()->mesh_surface_set_material(visual.mesh, static_cast<int32_t>(i),
                                              material.is_valid() ? material->get_rid()
                                                                  : godot::RID());
    }
}

void BuiltoWorld::fill_mesh(const Job& job, Visual& visual) const {
    visual.mesh = renderer()->mesh_create();
    visual.skins.clear();
    for (const Skin skin : {kGround, kTurf, kFoot}) {
        if (!job.surfaces[skin].is_empty()) {
            renderer()->mesh_add_surface_from_arrays(
                visual.mesh, godot::RenderingServer::PRIMITIVE_TRIANGLES, job.surfaces[skin]);
            visual.skins.push_back(skin);
        }
    }
    paint_mesh(visual);
}

void BuiltoWorld::set_viewer(const godot::Vector3& position) {
    if (world_ != nullptr) {
        streamer_.set_viewer(to_coord(static_cast<double>(position.x)),
                             to_coord(static_cast<double>(position.z)));
    }
}

bool BuiltoWorld::is_settled() const {
    return world_ != nullptr && streamer_.settled();
}

double BuiltoWorld::get_surface_height(double x, double z) const {
    return world_ != nullptr ? world_->field().natural_surface(x, z) : 0.0;
}

godot::String BuiltoWorld::get_fingerprint() const {
    return world_ != nullptr
               ? godot::String::num_uint64(world_->terrain().generator().fingerprint(), 16, true)
                     .pad_zeros(8)
               : godot::String();
}

godot::Dictionary BuiltoWorld::get_stats() const {
    int64_t triangles = 0;
    for (const auto& [key, visual] : visuals_) {
        triangles += visual.triangles;
    }
    godot::Dictionary stats;
    stats["tiles"] = static_cast<int64_t>(visuals_.size());
    stats["triangles"] = triangles;
    stats["jobs"] = static_cast<int64_t>(jobs_.size());
    stats["edited"] = world_ != nullptr ? static_cast<int64_t>(world_->terrain().chunk_count()) : 0;
    stats["resting"] = world_ == nullptr || world_->resting();
    return stats;
}

void BuiltoWorld::_process(double /*delta*/) {
    if (world_ == nullptr || !is_inside_tree()) {
        return;
    }
    apply_changes();
    collect_finished();
    apply_changes();
    mark_stale();
    launch_jobs();
}

void BuiltoWorld::_physics_process(double delta) {
    if (world_ == nullptr) {
        return;
    }
    constexpr double kTick = 1.0 / world::World::kTicksPerSecond;
    // После долгой паузы мир не навёрстывает её рывком.
    untold_time_ = std::min(untold_time_ + delta, kTick * 3);
    while (untold_time_ >= kTick) {
        world_->tick();
        untold_time_ -= kTick;
    }
}

godot::Dictionary BuiltoWorld::aim(const godot::Vector3& origin, const godot::Vector3& direction,
                                   double reach) const {
    godot::Dictionary result;
    if (world_ == nullptr) {
        return result;
    }
    const terrain::Hit hit =
        terrain::cast_ray(world_->field(), to_core(origin), normalized(to_core(direction)), reach);
    if (hit.found) {
        const godot::Vector3 position = to_godot(hit.position);
        result["position"] = position;
        result["normal"] = to_godot(hit.normal);
        result["loose"] = world_->loose_at(to_point(position));
    }
    return result;
}

int64_t BuiltoWorld::run(const commands::Command& command) {
    if (world_ == nullptr) {
        return 0;
    }
    const int64_t moved = world_->apply(command).moved;
    announce_throws();
    return moved;
}

int64_t BuiltoWorld::dig(const godot::Vector3& position, const godot::Vector3& normal,
                         const godot::Vector3& direction, const godot::Vector3& feet) {
    const terrain::Hit hit{true, to_core(position), to_core(normal)};
    return run(tools::plan_blow(hit, normalized(to_core(direction)), to_core(feet)));
}

int64_t BuiltoWorld::collect(const godot::Vector3& position, double radius, int64_t limit) {
    return run(commands::Collect{to_point(position), to_coord(radius), limit});
}

int64_t BuiltoWorld::pour(const godot::Vector3& from, const godot::Vector3& position,
                          const godot::Vector3& normal, int64_t amount) {
    const godot::Vector3 place = position + normal * static_cast<real_t>(0.3);
    return run(commands::Pour{to_point(from), to_point(place), amount});
}

int64_t BuiltoWorld::stomp(const godot::Vector3& feet) {
    return world_ != nullptr ? world_->apply(commands::Stomp{to_point(feet)}).stomps_left : -1;
}

void BuiltoWorld::mark_stale() {
    for (const terrain::NodeBox& box : world_->take_changed()) {
        const auto check = [&](const terrain::TileKey& key) {
            const terrain::NodeBox reach = meshing::TileMesher::reach(key);
            if (box.min.x <= reach.max.x && box.max.x >= reach.min.x && box.min.z <= reach.max.z &&
                box.max.z >= reach.min.z) {
                stale_.insert(key);
            }
        };
        for (const auto& [key, visual] : visuals_) {
            check(key);
        }
        for (const std::unique_ptr<Job>& job : jobs_) {
            check(job->key);
        }
    }
}

void BuiltoWorld::announce_throws() {
    const auto place = [](const terrain::Point& p) {
        return godot::Vector3(to_metres(p.x), to_metres(p.y), to_metres(p.z));
    };
    for (const world::Throw& clod : world_->take_throws()) {
        emit_signal("clod_thrown", place(clod.from), place(clod.to),
                    static_cast<double>(clod.ticks) / world::World::kTicksPerSecond,
                    static_cast<double>(clod.amount) /
                        static_cast<double>(terrain::kFillPerCubicMetre));
    }
}

bool BuiltoWorld::in_work(const terrain::TileKey& key) const {
    return std::any_of(jobs_.begin(), jobs_.end(),
                       [&](const std::unique_ptr<Job>& job) { return job->key == key; });
}

void BuiltoWorld::collect_finished() {
    godot::WorkerThreadPool* pool = godot::WorkerThreadPool::get_singleton();
    const Clock::time_point deadline = Clock::now() + kUploadBudget;
    for (auto it = jobs_.begin(); it != jobs_.end() && Clock::now() < deadline;) {
        if (!pool->is_task_completed((*it)->task)) {
            ++it;
            continue;
        }
        pool->wait_for_task_completion((*it)->task);
        const std::unique_ptr<Job> job = std::move(*it);
        it = jobs_.erase(it);
        if (job->update) {
            update_visual(*job);
        } else if (streamer_.finish(job->key)) {
            create_visual(*job);
        }
    }
}

void BuiltoWorld::launch_jobs() {
    for (auto it = stale_.begin(); it != stale_.end() && jobs_.size() < kMaxJobs + kMaxUpdates;) {
        const terrain::TileKey key = *it;
        if (in_work(key)) {
            ++it; // Тайл ещё строится по старому снимку. Обновим, когда закончит.
            continue;
        }
        const auto visual = visuals_.find(key);
        if (visual != visuals_.end()) {
            const Clock::time_point now = Clock::now();
            if (now - visual->second.updated < kUpdateInterval) {
                ++it;
                continue;
            }
            visual->second.updated = now;
            launch(key, true);
        }
        it = stale_.erase(it);
    }
    while (jobs_.size() < kMaxJobs) {
        const std::optional<terrain::TileKey> key = streamer_.take_next();
        if (!key.has_value()) {
            return;
        }
        launch(*key, false);
    }
}

void BuiltoWorld::launch(const terrain::TileKey& key, bool update) {
    auto job = std::make_unique<Job>(
        key, world_->terrain().snapshot(meshing::TileMesher::reach(key)), update);
    job->serial = next_serial_++;
    job->task = godot::WorkerThreadPool::get_singleton()->add_native_task(&Job::run, job.get(),
                                                                          update, "builto tile");
    jobs_.push_back(std::move(job));
}

void BuiltoWorld::apply_changes() {
    const terrain::TileStreamer::Changes changes = streamer_.take_changes();
    for (const terrain::TileKey& key : changes.shown) {
        renderer()->instance_set_visible(visuals_.at(key).instance, true);
    }
    for (const auto* keys : {&changes.removed, &changes.discarded}) {
        for (const terrain::TileKey& key : *keys) {
            const auto it = visuals_.find(key);
            free_visual(it->second);
            visuals_.erase(it);
        }
    }
}

void BuiltoWorld::create_visual(const Job& job) {
    Visual visual;
    visual.triangles = job.triangles;
    visual.serial = job.serial;
    fill_mesh(job, visual);
    visual.instance = renderer()->instance_create2(visual.mesh, get_world_3d()->get_scenario());
    renderer()->instance_set_visible(visual.instance, false);
    renderer()->instance_set_transform(visual.instance,
                                       godot::Transform3D(godot::Basis(), job.origin));
    renderer()->instance_geometry_set_cast_shadows_setting(
        visual.instance, job.key.level == 0 ? godot::RenderingServer::SHADOW_CASTING_SETTING_ON
                                            : godot::RenderingServer::SHADOW_CASTING_SETTING_OFF);
    visuals_.emplace(job.key, visual);
}

void BuiltoWorld::update_visual(const Job& job) {
    const auto it = visuals_.find(job.key);
    if (it == visuals_.end() || it->second.serial > job.serial) {
        return; // Пока строили, игрок ушёл или кусок уже новее.
    }
    Visual& visual = it->second;
    const godot::RID previous = visual.mesh;
    fill_mesh(job, visual);
    renderer()->instance_set_base(visual.instance, visual.mesh);
    renderer()->instance_set_transform(visual.instance,
                                       godot::Transform3D(godot::Basis(), job.origin));
    renderer()->free_rid(previous);
    visual.triangles = job.triangles;
    visual.serial = job.serial;
}

void BuiltoWorld::free_visual(const Visual& visual) {
    renderer()->free_rid(visual.instance);
    renderer()->free_rid(visual.mesh);
}

void BuiltoWorld::_bind_methods() {
    using godot::ClassDB;
    using godot::D_METHOD;
    ClassDB::bind_method(D_METHOD("start", "seed"), &BuiltoWorld::start);
    ClassDB::bind_method(D_METHOD("stop"), &BuiltoWorld::stop);
    ClassDB::bind_method(D_METHOD("set_material", "material"), &BuiltoWorld::set_material);
    ClassDB::bind_method(D_METHOD("get_material"), &BuiltoWorld::get_material);
    ClassDB::bind_method(D_METHOD("set_turf_material", "material"),
                         &BuiltoWorld::set_turf_material);
    ClassDB::bind_method(D_METHOD("get_turf_material"), &BuiltoWorld::get_turf_material);
    ClassDB::bind_method(D_METHOD("set_foot_material", "material"),
                         &BuiltoWorld::set_foot_material);
    ClassDB::bind_method(D_METHOD("get_foot_material"), &BuiltoWorld::get_foot_material);
    ClassDB::bind_method(D_METHOD("set_viewer", "position"), &BuiltoWorld::set_viewer);
    ClassDB::bind_method(D_METHOD("is_settled"), &BuiltoWorld::is_settled);
    ClassDB::bind_method(D_METHOD("get_surface_height", "x", "z"),
                         &BuiltoWorld::get_surface_height);
    ClassDB::bind_method(D_METHOD("get_fingerprint"), &BuiltoWorld::get_fingerprint);
    ClassDB::bind_method(D_METHOD("get_stats"), &BuiltoWorld::get_stats);
    ClassDB::bind_method(D_METHOD("aim", "origin", "direction", "reach"), &BuiltoWorld::aim);
    ClassDB::bind_method(D_METHOD("dig", "position", "normal", "direction", "feet"),
                         &BuiltoWorld::dig);
    ClassDB::bind_method(D_METHOD("collect", "position", "radius", "limit"), &BuiltoWorld::collect);
    ClassDB::bind_method(D_METHOD("pour", "from", "position", "normal", "amount"),
                         &BuiltoWorld::pour);
    ClassDB::bind_method(D_METHOD("stomp", "feet"), &BuiltoWorld::stomp);
    ADD_SIGNAL(godot::MethodInfo("clod_thrown",
                                 godot::PropertyInfo(godot::Variant::VECTOR3, "from"),
                                 godot::PropertyInfo(godot::Variant::VECTOR3, "to"),
                                 godot::PropertyInfo(godot::Variant::FLOAT, "seconds"),
                                 godot::PropertyInfo(godot::Variant::FLOAT, "cubic_metres")));
    ClassDB::bind_integer_constant(get_class_static(), "", "FILL_PER_CUBIC_METRE",
                                   terrain::kFillPerCubicMetre);
    ADD_PROPERTY(godot::PropertyInfo(godot::Variant::OBJECT, "material",
                                     godot::PROPERTY_HINT_RESOURCE_TYPE, "Material"),
                 "set_material", "get_material");
    ADD_PROPERTY(godot::PropertyInfo(godot::Variant::OBJECT, "turf_material",
                                     godot::PROPERTY_HINT_RESOURCE_TYPE, "Material"),
                 "set_turf_material", "get_turf_material");
    ADD_PROPERTY(godot::PropertyInfo(godot::Variant::OBJECT, "foot_material",
                                     godot::PROPERTY_HINT_RESOURCE_TYPE, "Material"),
                 "set_foot_material", "get_foot_material");
}

} // namespace builto::bridge
