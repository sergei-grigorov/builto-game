#include "builto/neat.hpp"

#include <algorithm>
#include <array>
#include <cmath>

namespace builto {
namespace {

// Том Форсайт, Linear-Speed Vertex Cache Optimisation: у каждой вершины есть цена - недавно
// посчитанная дороже, и та, у которой осталось мало треугольников, тоже, чтобы не бросать одиночек.
// Следующим идёт треугольник с наибольшей суммой цен среди тех, чьи вершины ещё помнят.
constexpr std::size_t MEMORY = 16; // столько вершин помним наверняка
constexpr std::size_t MANY = 32;

struct Prices {
    std::array<float, MEMORY + 3> place{};
    std::array<float, MANY + 1> left{};
    Prices() {
        for (std::size_t i = 0; i < MEMORY; ++i)
            place[i] =
                i < 3 ? 0.75F
                      : std::pow(1.0F - static_cast<float>(i - 3) / static_cast<float>(MEMORY - 3),
                                 1.5F);
        for (std::size_t i = 1; i <= MANY; ++i)
            left[i] = 2.0F / std::sqrt(static_cast<float>(i));
    }
};

} // namespace

std::vector<std::int32_t> neat(const std::vector<std::int32_t>& idx, std::size_t count) {
    static const Prices prices;
    const std::size_t tris = idx.size() / 3;
    if (tris < 2)
        return idx;
    const auto corner = [&idx](std::size_t i) { return static_cast<std::size_t>(idx[i]); };
    // Чьи треугольники: у вершины v они лежат с from[v], живых left[v].
    std::vector<std::uint32_t> from(count + 1, 0);
    std::vector<std::uint32_t> left(count, 0);
    for (std::size_t i = 0; i < tris * 3; ++i)
        ++left[corner(i)];
    for (std::size_t v = 0; v < count; ++v)
        from[v + 1] = from[v] + left[v];
    std::vector<std::uint32_t> own(tris * 3);
    std::vector<std::uint32_t> put(from.begin(), from.end() - 1);
    for (std::size_t i = 0; i < tris * 3; ++i)
        own[put[corner(i)]++] = static_cast<std::uint32_t>(i / 3);

    const auto worth = [&](std::size_t v, std::size_t at) {
        const std::uint32_t n = left[v];
        if (n == 0)
            return 0.0F;
        return prices.left[std::min<std::size_t>(n, MANY)] +
               (at < MEMORY ? prices.place[at] : 0.0F);
    };
    std::vector<float> price(count);
    for (std::size_t v = 0; v < count; ++v)
        price[v] = worth(v, MEMORY);
    std::vector<char> done(tris, 0);
    std::vector<std::int32_t> out;
    out.reserve(tris * 3);

    std::array<std::size_t, MEMORY + 3> held{}; // от самой свежей
    std::size_t held_n = 0;
    std::size_t next = 0; // первый ещё не взятый: сюда возвращаемся, когда помнить нечего
    std::size_t best = 0;
    for (std::size_t turn = 0; turn < tris; ++turn) {
        if (best == tris) {
            while (done[next] != 0)
                ++next;
            best = next;
        }
        done[best] = 1;
        std::array<std::size_t, MEMORY + 3> now{};
        std::size_t now_n = 0;
        for (std::size_t k = 0; k < 3; ++k) {
            const std::size_t v = corner(best * 3 + k);
            out.push_back(idx[best * 3 + k]);
            // Взятый треугольник уходит в конец списка своей вершины.
            const auto first = own.begin() + static_cast<std::ptrdiff_t>(from[v]);
            const auto last = first + static_cast<std::ptrdiff_t>(left[v]);
            const auto it = std::find(first, last, static_cast<std::uint32_t>(best));
            if (it != last) {
                std::iter_swap(it, last - 1);
                --left[v];
            }
            if (std::find(now.begin(), now.begin() + static_cast<std::ptrdiff_t>(now_n), v) ==
                now.begin() + static_cast<std::ptrdiff_t>(now_n))
                now[now_n++] = v;
        }
        const std::size_t fresh = now_n;
        for (std::size_t i = 0; i < held_n; ++i)
            if (std::find(now.begin(), now.begin() + static_cast<std::ptrdiff_t>(fresh), held[i]) ==
                now.begin() + static_cast<std::ptrdiff_t>(fresh))
                now[now_n++] = held[i];
        for (std::size_t i = 0; i < now_n; ++i)
            price[now[i]] = worth(now[i], i);
        best = tris;
        float most = -1.0F;
        for (std::size_t i = 0; i < now_n; ++i) {
            const std::size_t v = now[i];
            for (std::uint32_t t = from[v]; t < from[v] + left[v]; ++t) {
                const std::size_t q = own[t];
                const float sum =
                    price[corner(q * 3)] + price[corner(q * 3 + 1)] + price[corner(q * 3 + 2)];
                if (sum > most) {
                    most = sum;
                    best = q;
                }
            }
        }
        held_n = std::min(now_n, MEMORY);
        held = now;
    }
    return out;
}

} // namespace builto
