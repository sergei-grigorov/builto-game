#include "builto/look/dab_texture.hpp"

#include <algorithm>
#include <cmath>

namespace builto::look {
namespace {

float random_share(int x, int y, unsigned salt) {
    unsigned hash = static_cast<unsigned>(x) * 374761393U + static_cast<unsigned>(y) * 668265263U +
                    salt * 1274126177U;
    hash = (hash ^ (hash >> 13U)) * 1274126177U;
    hash ^= hash >> 16U;
    hash *= 2246822519U;
    hash ^= hash >> 13U;
    return static_cast<float>(hash & 0xFFFFFFU) / 16777216.0F;
}

struct Dab {
    float x;
    float y;
    float order; ///< Кто лежит сверху.
    float cosine;
    float sine;
    float radius;
    float tint;
};

std::uint8_t to_byte(float value) {
    return static_cast<std::uint8_t>(std::clamp(std::lround(value), 0L, 255L));
}

} // namespace

std::vector<std::uint8_t> DabTexture::make(int size, int cells) {
    constexpr float kSquash = 1.45F; ///< Мазок вытянут вдоль.
    std::vector<Dab> dabs(static_cast<std::size_t>(cells * cells));
    for (int x = 0; x < cells; ++x) {
        for (int y = 0; y < cells; ++y) {
            // Все мазки смотрят примерно в одну сторону, как трава под ветром.
            const float angle = 0.5F + (random_share(x, y, 4) - 0.5F) * 1.5F;
            dabs[static_cast<std::size_t>(x * cells + y)] = {
                0.1F + 0.8F * random_share(x, y, 0),
                0.1F + 0.8F * random_share(x, y, 1),
                random_share(x, y, 2),
                std::cos(angle),
                std::sin(angle),
                0.62F + 0.34F * random_share(x, y, 3),
                random_share(x, y, 5),
            };
        }
    }

    std::vector<std::uint8_t> pixels(static_cast<std::size_t>(size) *
                                     static_cast<std::size_t>(size) * 4);
    auto pixel = pixels.begin();
    const float cells_per_pixel = static_cast<float>(cells) / static_cast<float>(size);
    for (int row = 0; row < size; ++row) {
        for (int column = 0; column < size; ++column) {
            const float px = (static_cast<float>(column) + 0.5F) * cells_per_pixel;
            const float py = (static_cast<float>(row) + 0.5F) * cells_per_pixel;
            const int cell_x = static_cast<int>(px);
            const int cell_y = static_cast<int>(py);
            float best = -1;
            float nearest = 1e9F;
            float shift_x = 0;
            float shift_y = 0;
            float tint = 0.5F;
            for (int i = cell_x - 1; i <= cell_x + 1; ++i) {
                for (int j = cell_y - 1; j <= cell_y + 1; ++j) {
                    const Dab& dab = dabs[static_cast<std::size_t>(((i + cells) % cells) * cells +
                                                                   (j + cells) % cells)];
                    const float dx = px - (static_cast<float>(i) + dab.x);
                    const float dy = py - (static_cast<float>(j) + dab.y);
                    const float along = dx * dab.cosine + dy * dab.sine;
                    const float across = (dy * dab.cosine - dx * dab.sine) * kSquash;
                    const float reach =
                        (along * along + across * across) / (dab.radius * dab.radius);
                    // Просвет между мазками достаётся ближайшему из них.
                    const bool on_top = reach < 1 ? dab.order > best : best < 0 && reach < nearest;
                    if (on_top) {
                        best = reach < 1 ? dab.order : best;
                        nearest = reach;
                        shift_x = -dx;
                        shift_y = -dy;
                        tint = dab.tint;
                    }
                }
            }
            const float to_bytes = 256.0F * kOffsetScale / static_cast<float>(cells);
            *pixel++ = to_byte(128 + shift_x * to_bytes);
            *pixel++ = to_byte(128 + shift_y * to_bytes);
            *pixel++ = to_byte(tint * 255);
            *pixel++ = 255;
        }
    }
    return pixels;
}

} // namespace builto::look
