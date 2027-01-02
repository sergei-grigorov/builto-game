#pragma once
#include "builto/world.hpp"

#include <array>
#include <unordered_map>
#include <vector>

namespace builto {

/// Деталь постройки глазами расчёта прочности: брусок с массой и запасом.
struct Part {
    Vec3 pos;
    Vec3 ax[3]; // оси, единичные
    Vec3 half;  // половины размеров по осям
    float mass = 1;
    float bend = 1;  // сколько кг выдержит на пролёте 1 м
    float crush = 1; // сколько кг выдержит сверху
    float joint = 0; // сколько кг держит связь с соседом сбоку: клин, гвоздь, раствор
    float press = 1e6F; // сколько кг держит метр опоры под деталью
    float extra = 0;    // груз сверху: снег, вещи
    bool grounded = false;
    bool roof = false; // кровля: держится только на стропилах и стенах, не на соседнем куске кровли
    bool pinned = false; // доска, прибитая к стене: висит на своих клиньях, соседнюю снизу не давит
    std::uint8_t loose = 0; // чем деталь не держится, см. LAID, SEVERED, STUB
};

/// Бревно лежит на бревне: на том, что сверху вдоль него, оно не висит, а торец в торец почти не
/// держит.
inline constexpr std::uint8_t LAID = 1;
/// Перерублено: на одном конце держится, только пока плечо короткое.
inline constexpr std::uint8_t SEVERED = 2;
/// Перерублено с обеих сторон: с бревна под собой скатывается, держит лишь то, что лежит поперёк.
inline constexpr std::uint8_t STUB = 4;
/// Доска настила, балка, кронштейн: стена, что касается их края, стоит на нижней стене, а не на
/// них.
inline constexpr std::uint8_t BOARD = 8;
/// Шпангоут: стоит на киле врубленной пяткой. Он выше и шире самого себя в разы, и плечо от его
/// середины до киля - высота, а не свес.
inline constexpr std::uint8_t HEEL = 16;

struct Verdict {
    std::vector<std::int32_t> fall;                     // не держатся ни за что
    std::vector<std::int32_t> crack;                    // сломались от груза
    std::vector<std::pair<std::int32_t, float>> stress; // напряжённые, 0.6..1
};

/// Прочность построек: вес идёт сверху вниз до земли. Считается только связный кусок вокруг
/// изменения. Расчёт помечает детали прямо в себе, поэтому звать его можно из одного потока.
class Structure {
public:
    void add(std::int32_t id, const Part& p);
    /// Влить готовый кусок. В нём детали стоят под номерами 0, 1, 2...; ids[i] - под каким номером
    /// i-я встанет здесь, меньше нуля - её уже нет. Сам кусок пустеет. Собирать его можно в другом
    /// потоке: пока он не влит, он ни с чем не связан.
    void join(Structure&& other, const std::vector<std::int32_t>& ids);
    /// То же в два приёма: lay ставит кусок на место сразу, а связывает его с теми, кто стоял
    /// рядом, knit - по most деталей за раз. Правда - связано всё. До этого дом держится сам за
    /// себя.
    void lay(Structure&& other, const std::vector<std::int32_t>& ids);
    bool knit(std::size_t most);
    void remove(std::int32_t id);
    void set_grounded(std::int32_t id, bool v);
    void set_extra(std::int32_t id, float v);
    void set_loose(std::int32_t id, std::uint8_t v);
    [[nodiscard]] bool has(std::int32_t id) const { return parts_.contains(id); }
    [[nodiscard]] std::vector<std::int32_t> neighbors(std::int32_t id) const;
    [[nodiscard]] std::vector<std::int32_t> cluster(std::int32_t id, std::size_t limit) const;
    /// most - сколько деталей смотреть вокруг, самое большее. Дальше постройка считается опорой.
    [[nodiscard]] Verdict solve(const std::vector<std::int32_t>& seeds,
                                std::size_t most = 6000) const;
    /// Все детали с их номерами: для копии, которую считает другой поток.
    [[nodiscard]] std::vector<std::pair<std::int32_t, Part>> list() const;
    [[nodiscard]] std::size_t size() const { return parts_.size(); }
    [[nodiscard]] std::vector<std::int32_t> near(Vec3 p, float r) const;
    void clear();

private:
    struct Node;
    struct Link {
        std::int32_t to;
        bool under;
        float lo, hi;
        float gain;
        const Node* node = nullptr;
        bool along = false; // такой же брус идёт вдоль меня
        bool over = false;  // сосед лежит выше
    }; // under: сосед снизу держит меня на отрезке lo..hi моей длинной оси
    struct Node {
        Part p;
        int axis;
        std::vector<Link> links;
        std::int32_t id = 0;
        mutable std::uint32_t mark = 0; // в каком расчёте деталь участвует
        mutable std::int32_t slot = 0; // её номер в этом расчёте
    };
    static Link link(const Node& me, const Node& it);
    void topple(const std::vector<const Node*>& group, std::vector<char>& held) const;
    /// Сколько метров по горизонтали от каждой детали до той, что стоит на опоре: ноль - стоит сама,
    /// меньше нуля - висит на соседе, который стоит. whole - дальше этого номера край расчёта.
    [[nodiscard]] std::vector<float> overhang(const std::vector<const Node*>& group,
                                              const std::vector<char>& held,
                                              std::size_t whole) const;
    /// Сетка соседей в несколько рядов: в каждом детали не длиннее её клетки. В одной на всех хватало одного киля или вала на город, чтобы
    /// вокруг каждой дощечки перебирали весь квартал.
    struct Spot {
        std::int32_t id;
        float r;
        Vec3 pos;
    };
    using Row = std::unordered_map<ChunkKey, std::vector<Spot>, KeyHash>;
    static constexpr std::size_t kRows = 8; // клетки 2, 4, ... 256 м
    static std::size_t row(float r);
    static ChunkKey bucket(Vec3 p, std::size_t row);
    void place(const Node& n);
    std::unordered_map<std::int32_t, Node> parts_;
    mutable std::uint32_t round_ = 0;
    std::array<Row, kRows> grid_;
    std::vector<std::int32_t> fresh_; // ещё не связаны с соседями, см. knit
};

[[nodiscard]] bool touch_boxes(const Part& a, const Part& b, float gap);

} // namespace builto
