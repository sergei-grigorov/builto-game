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

/// Высота круглого фестона в точке: 0 у края, до 1 в середине. Самый высокий из соседних.
float scallop(float px, float py, int cells) {
    const int cell_x = static_cast<int>(px);
    const int cell_y = static_cast<int>(py);
    float highest = 0;
    for (int i = cell_x - 1; i <= cell_x + 1; ++i) {
        for (int j = cell_y - 1; j <= cell_y + 1; ++j) {
            const int x = (i + cells) % cells;
            const int y = (j + cells) % cells;
            const float dx = px - (static_cast<float>(i) + 0.3F + 0.4F * random_share(x, y, 6));
            const float dy = py - (static_cast<float>(j) + 0.3F + 0.4F * random_share(x, y, 7));
            const float inside = 1 - (dx * dx + dy * dy) / 0.6F;
            if (inside > 0) {
                highest =
                    std::max(highest, std::sqrt(inside) * (0.6F + 0.4F * random_share(x, y, 8)));
            }
        }
    }
    return highest;
}

std::vector<Dab> lay_dabs(int cells) {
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

    return dabs;
}

/// Нарисовать мазки на квадрате size x size и дописать его в конец pixels.
void draw(const std::vector<Dab>& dabs, int cells, int size, std::vector<std::uint8_t>& pixels) {
    constexpr float kSquash = 1.45F; ///< Мазок вытянут вдоль.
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
            const float to_bytes =
                256.0F * static_cast<float>(DabTexture::kOffsetScale) / static_cast<float>(cells);
            pixels.push_back(to_byte(128 + shift_x * to_bytes));
            pixels.push_back(to_byte(128 + shift_y * to_bytes));
            pixels.push_back(to_byte(tint * 255));
            pixels.push_back(to_byte(scallop(px, py, cells) * 255));
        }
    }
}

/// Дописать копию вдвое мельче, усреднив последнюю копию со стороной 2 * size.
void halve(int size, std::vector<std::uint8_t>& pixels) {
    const auto row = static_cast<std::size_t>(size) * 8;
    const std::size_t source = pixels.size() - row * static_cast<std::size_t>(size) * 2;
    for (std::size_t y = 0; y < static_cast<std::size_t>(size); ++y) {
        for (std::size_t x = 0; x < static_cast<std::size_t>(size); ++x) {
            const std::size_t at = source + y * 2 * row + x * 8;
            for (std::size_t c = at; c < at + 4; ++c) {
                const int sum = pixels[c] + pixels[c + 4] + pixels[c + row] + pixels[c + row + 4];
                pixels.push_back(static_cast<std::uint8_t>((sum + 2) / 4));
            }
        }
    }
}

} // namespace

std::vector<std::uint8_t> DabTexture::make(int size, int cells) {
    const std::vector<Dab> dabs = lay_dabs(cells);
    std::vector<std::uint8_t> pixels;
    pixels.reserve(static_cast<std::size_t>(size) * static_cast<std::size_t>(size) * 16 / 3 + 4);
    for (int side = size; side > 0; side /= 2) {
        // Пока мазок занимает хотя бы три точки, рисуем его заново: у усреднённого по краю шла бы
        // кайма чужого оттенка.
        if (side == size || side >= cells * 3) {
            draw(dabs, cells, side, pixels);
        } else {
            halve(side, pixels);
        }
    }
    return pixels;
}

} // namespace builto::look
