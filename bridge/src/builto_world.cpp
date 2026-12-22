#include "builto_world.hpp"

#include <godot_cpp/classes/rendering_server.hpp>
#include <godot_cpp/classes/worker_thread_pool.hpp>
#include <godot_cpp/classes/world3d.hpp>
#include <godot_cpp/core/class_db.hpp>
#include <godot_cpp/variant/packed_int32_array.hpp>
#include <godot_cpp/variant/packed_vector3_array.hpp>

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
/// Время главного потока на передачу готовой земли движку за один кадр.
constexpr std::chrono::microseconds kUploadBudget{2000};

godot::RenderingServer* renderer() {
    return godot::RenderingServer::get_singleton();
}

float to_metres(Coord value) {
    return static_cast<float>(static_cast<double>(value) / static_cast<double>(kUnitsPerMetre));
}

Coord to_coord(double value) {
    return static_cast<Coord>(std::floor(value * static_cast<double>(kUnitsPerMetre)));
}

godot::PackedVector3Array pack(const std::vector<Vec3f>& source) {
    static_assert(sizeof(godot::Vector3) == sizeof(Vec3f));
    godot::PackedVector3Array packed;
    packed.resize(static_cast<int64_t>(source.size()));
    std::memcpy(static_cast<void*>(packed.ptrw()), source.data(), source.size() * sizeof(Vec3f));
    return packed;
}

} // namespace

/// Задача на один тайл. Пока она в работе, поля трогает только фоновый поток.
struct BuiltoWorld::Job {
    terrain::TileKey key;
    worldgen::HillsGenerator generator;
    int64_t task = 0;

    godot::Array surface;
    godot::Vector3 origin;
    int64_t triangles = 0;

    Job(const terrain::TileKey& tile, const worldgen::HillsGenerator& source)
        : key(tile), generator(source) {}

    static void run(void* data) {
        // Рабочая память своя у каждого потока и живёт между задачами.
        thread_local meshing::TileMesher mesher;
        thread_local meshing::TileMesh tile;
        Job& job = *static_cast<Job*>(data);
        mesher.build(job.generator, job.key, tile);

        godot::PackedInt32Array indices;
        indices.resize(static_cast<int64_t>(tile.mesh.indices.size()));
        std::memcpy(indices.ptrw(), tile.mesh.indices.data(),
                    tile.mesh.indices.size() * sizeof(std::uint32_t));

        job.surface.resize(godot::RenderingServer::ARRAY_MAX);
        job.surface[godot::RenderingServer::ARRAY_VERTEX] = pack(tile.mesh.positions);
        job.surface[godot::RenderingServer::ARRAY_NORMAL] = pack(tile.mesh.normals);
        job.surface[godot::RenderingServer::ARRAY_INDEX] = indices;
        job.origin = {to_metres(tile.origin_x), to_metres(tile.origin_y), to_metres(tile.origin_z)};
        job.triangles = static_cast<int64_t>(tile.mesh.indices.size() / 3);
    }
};

BuiltoWorld::BuiltoWorld() = default;

BuiltoWorld::~BuiltoWorld() {
    stop();
}

void BuiltoWorld::start(int64_t seed) {
    stop();
    generator_ = std::make_unique<worldgen::HillsGenerator>(static_cast<std::uint64_t>(seed));
    field_ = std::make_unique<terrain::HillsField>(*generator_);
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
    field_.reset();
    generator_.reset();
}

void BuiltoWorld::_exit_tree() {
    stop();
}

void BuiltoWorld::set_material(const godot::Ref<godot::Material>& material) {
    material_ = material;
    for (const auto& [key, visual] : visuals_) {
        renderer()->instance_geometry_set_material_override(
            visual.instance, material_.is_valid() ? material_->get_rid() : godot::RID());
    }
}

void BuiltoWorld::set_viewer(const godot::Vector3& position) {
    if (generator_ != nullptr) {
        streamer_.set_viewer(to_coord(static_cast<double>(position.x)),
                             to_coord(static_cast<double>(position.z)));
    }
}

bool BuiltoWorld::is_settled() const {
    return generator_ != nullptr && streamer_.settled();
}

double BuiltoWorld::get_surface_height(double x, double z) const {
    return field_ != nullptr ? field_->surface(x, z) : 0.0;
}

godot::String BuiltoWorld::get_fingerprint() const {
    return generator_ != nullptr
               ? godot::String::num_uint64(generator_->fingerprint(), 16, true).pad_zeros(8)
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
    return stats;
}

void BuiltoWorld::_process(double /*delta*/) {
    if (generator_ == nullptr || !is_inside_tree()) {
        return;
    }
    apply_changes();
    collect_finished();
    apply_changes();
    launch_jobs();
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
        if (streamer_.finish(job->key)) {
            create_visual(*job);
        }
    }
}

void BuiltoWorld::launch_jobs() {
    while (jobs_.size() < kMaxJobs) {
        const std::optional<terrain::TileKey> key = streamer_.take_next();
        if (!key.has_value()) {
            return;
        }
        auto job = std::make_unique<Job>(*key, *generator_);
        job->task = godot::WorkerThreadPool::get_singleton()->add_native_task(&Job::run, job.get(),
                                                                              false, "builto tile");
        jobs_.push_back(std::move(job));
    }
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
    visual.mesh = renderer()->mesh_create();
    renderer()->mesh_add_surface_from_arrays(
        visual.mesh, godot::RenderingServer::PRIMITIVE_TRIANGLES, job.surface);
    visual.instance = renderer()->instance_create2(visual.mesh, get_world_3d()->get_scenario());
    renderer()->instance_set_visible(visual.instance, false);
    renderer()->instance_set_transform(visual.instance,
                                       godot::Transform3D(godot::Basis(), job.origin));
    renderer()->instance_geometry_set_cast_shadows_setting(
        visual.instance, godot::RenderingServer::SHADOW_CASTING_SETTING_OFF);
    if (material_.is_valid()) {
        renderer()->instance_geometry_set_material_override(visual.instance, material_->get_rid());
    }
    visuals_.emplace(job.key, visual);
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
    ClassDB::bind_method(D_METHOD("set_viewer", "position"), &BuiltoWorld::set_viewer);
    ClassDB::bind_method(D_METHOD("is_settled"), &BuiltoWorld::is_settled);
    ClassDB::bind_method(D_METHOD("get_surface_height", "x", "z"),
                         &BuiltoWorld::get_surface_height);
    ClassDB::bind_method(D_METHOD("get_fingerprint"), &BuiltoWorld::get_fingerprint);
    ClassDB::bind_method(D_METHOD("get_stats"), &BuiltoWorld::get_stats);
    ADD_PROPERTY(godot::PropertyInfo(godot::Variant::OBJECT, "material",
                                     godot::PROPERTY_HINT_RESOURCE_TYPE, "Material"),
                 "set_material", "get_material");
}

} // namespace builto::bridge
