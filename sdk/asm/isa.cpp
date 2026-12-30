#include "isa.hpp"

#include <cctype>
#include <map>
#include <sstream>
#include <vector>

namespace {

std::string upper(std::string s) {
    for (char& c : s) c = std::toupper(static_cast<unsigned char>(c));
    return s;
}

std::vector<std::string> args(const std::string& line, size_t count) {
    std::string clean = line;
    auto cut = clean.find_first_of("#;");
    if (cut != std::string::npos) clean.erase(cut);
    auto slash = clean.find("//");
    if (slash != std::string::npos) clean.erase(slash);

    std::istringstream in(clean);
    std::vector<std::string> out;
    std::string token;
    while (in >> token) out.push_back(token);
    if (!out.empty()) out.erase(out.begin());
    if (out.size() != count) {
        throw std::invalid_argument("expected " + std::to_string(count) + " operands");
    }
    return out;
}

int parse_value(const std::string& s) {
    std::string t = s;
    if (t.size() > 1 && (t[0] == 'R' || t[0] == 'r')) t.erase(0, 1);
    size_t pos = 0;
    int value = std::stoi(t, &pos, 0);
    if (pos != t.size()) throw std::invalid_argument("bad operand: " + s);
    return value;
}

void parse_reg3(const std::string& line, int& out, int& lhs, int& rhs) {
    auto a = args(line, 3);
    out = parse_value(a[0]);
    lhs = parse_value(a[1]);
    rhs = parse_value(a[2]);
}

void parse_reg2(const std::string& line, int& out, int& lhs) {
    auto a = args(line, 2);
    out = parse_value(a[0]);
    lhs = parse_value(a[1]);
}

int parse_target(const std::string& token, const Ctx& ctx) {
    std::string label = token;
    if (!label.empty() && label.back() == ':') label.pop_back();
    auto it = ctx.labels.find(label);
    if (it != ctx.labels.end()) return it->second;
    return parse_value(token);
}

void parse_reg_value(const std::string& line, Ctx& ctx, int& reg, int& value) {
    auto a = args(line, 2);
    reg = parse_value(a[0]);
    value = parse_target(a[1], ctx);
}

} // namespace

void Nop::parse(const std::string& line, Ctx&) 
    { args(line, 0); }

void Add::parse(const std::string& line, Ctx&) 
    { parse_reg3(line, out, lhs, rhs); }

void Sub::parse(const std::string& line, Ctx&) 
    { parse_reg3(line, out, lhs, rhs); }

void And::parse(const std::string& line, Ctx&) 
    { parse_reg3(line, out, lhs, rhs); }

void Or::parse(const std::string& line, Ctx&) 
    { parse_reg3(line, out, lhs, rhs); }

void Xor::parse(const std::string& line, Ctx&) 
    { parse_reg3(line, out, lhs, rhs); }

void Not::parse(const std::string& line, Ctx&) 
    { parse_reg2(line, out, lhs); }

void Lshft::parse(const std::string& line, Ctx&) 
    { parse_reg3(line, out, lhs, rhs); }

void Rshft::parse(const std::string& line, Ctx&) 
    { parse_reg3(line, out, lhs, rhs); }

void Arshft::parse(const std::string& line, Ctx&) 
    { parse_reg3(line, out, lhs, rhs); }

void Clshft::parse(const std::string& line, Ctx&) 
    { parse_reg3(line, out, lhs, rhs); }

void Rev::parse(const std::string& line, Ctx&) 
    { parse_reg2(line, out, lhs); }

void Slt::parse(const std::string& line, Ctx&) 
    { parse_reg3(line, out, lhs, rhs); }

void Slte::parse(const std::string& line, Ctx&) 
    { parse_reg3(line, out, lhs, rhs); }

void Brz::parse(const std::string& line, Ctx& ctx) 
    { parse_reg_value(line, ctx, reg, value); }

void Bnz::parse(const std::string& line, Ctx& ctx) 
    { parse_reg_value(line, ctx, reg, value); }

void Lw::parse(const std::string& line, Ctx& ctx) {
    parse_reg_value(line, ctx, reg, value);
    subop = SUBOP;
}
void Sw::parse(const std::string& line, Ctx& ctx) {
    parse_reg_value(line, ctx, reg, value);
    subop = SUBOP;
}

void Mask::parse(const std::string& line, Ctx&) {
    auto a = args(line, 3);
    reg = parse_value(a[0]);
    std::string op = upper(a[1]);
    value = parse_value(a[2]);
    if (op == "AND") subop = AND;
    else if (op == "OR") subop = OR;
    else if (op == "XOR") subop = XOR;
    else if (op == "LI") subop = LI;
    else throw std::invalid_argument("unknown mask op: " + a[1]);
}

void MaskAnd::parse(const std::string& line, Ctx&) {
    auto a = args(line, 3);
    reg = parse_value(a[0]);
    value = parse_value(a[2]);
    subop = AND;
}

void MaskOr::parse(const std::string& line, Ctx&) {
    auto a = args(line, 3);
    reg = parse_value(a[0]);
    value = parse_value(a[2]);
    subop = OR;
}

void MaskXor::parse(const std::string& line, Ctx&) {
    auto a = args(line, 3);
    reg = parse_value(a[0]);
    value = parse_value(a[2]);
    subop = XOR;
}

void Li::parse(const std::string& line, Ctx&) {
    auto a = args(line, 2);
    reg = parse_value(a[0]);
    value = parse_value(a[1]);
    subop = LI;
}

std::unique_ptr<Inst> make_inst(const std::string& opcode) {
    using Factory = std::unique_ptr<Inst> (*)();
    static const std::map<std::string, Factory> factories = {
        {"NOP", [] { return std::unique_ptr<Inst>(std::make_unique<Nop>()); }},
        {"ADD", [] { return std::unique_ptr<Inst>(std::make_unique<Add>()); }},
        {"SUB", [] { return std::unique_ptr<Inst>(std::make_unique<Sub>()); }},
        {"AND", [] { return std::unique_ptr<Inst>(std::make_unique<And>()); }},
        {"OR", [] { return std::unique_ptr<Inst>(std::make_unique<Or>()); }},
        {"XOR", [] { return std::unique_ptr<Inst>(std::make_unique<Xor>()); }},
        {"NOT", [] { return std::unique_ptr<Inst>(std::make_unique<Not>()); }},
        {"LSHFT", [] { return std::unique_ptr<Inst>(std::make_unique<Lshft>()); }},
        {"RSHFT", [] { return std::unique_ptr<Inst>(std::make_unique<Rshft>()); }},
        {"ARSHFT", [] { return std::unique_ptr<Inst>(std::make_unique<Arshft>()); }},
        {"CLSHFT", [] { return std::unique_ptr<Inst>(std::make_unique<Clshft>()); }},
        {"REV", [] { return std::unique_ptr<Inst>(std::make_unique<Rev>()); }},
        {"SLT", [] { return std::unique_ptr<Inst>(std::make_unique<Slt>()); }},
        {"SLTE", [] { return std::unique_ptr<Inst>(std::make_unique<Slte>()); }},
        {"BRZ", [] { return std::unique_ptr<Inst>(std::make_unique<Brz>()); }},
        {"BNZ", [] { return std::unique_ptr<Inst>(std::make_unique<Bnz>()); }},
        {"LW", [] { return std::unique_ptr<Inst>(std::make_unique<Lw>()); }},
        {"SW", [] { return std::unique_ptr<Inst>(std::make_unique<Sw>()); }},
        {"MASK", [] { return std::unique_ptr<Inst>(std::make_unique<Mask>()); }},
        {"LI", [] { return std::unique_ptr<Inst>(std::make_unique<Li>()); }},
    };
    auto it = factories.find(upper(opcode));
    if (it == factories.end()) throw std::invalid_argument("unknown instruction: " + opcode);
    return it->second();
}
