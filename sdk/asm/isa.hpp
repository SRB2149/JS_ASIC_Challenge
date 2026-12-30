#pragma once

#include <map>
#include <memory>
#include <sstream>
#include <stdexcept>
#include <string>
#include <string_view>

struct BitField {
    std::string_view name;
    int width;
    int shift;

    constexpr int max_value() const {
        return (1 << width) - 1;
    }

    int encode(int value) const {
        int max = max_value();
        if (value < 0 || value > max) {
            std::ostringstream msg;
            msg << "Invalid " << name << ": 0x" << std::hex << value
                << " (must be 0..0x" << max << ")";
            throw std::invalid_argument(msg.str());
        }
        return (value & max) << shift;
    }
};

class Ctx {
public:
    int line = 0;
    std::map<std::string, int> labels;

    bool parse_label(const std::string& token) {
        if (token.empty() || token.back() != ':') return false;
        labels[token.substr(0, token.size() - 1)] = line;
        return true;
    }
};

class Inst {
public:
    virtual ~Inst() = default;
    virtual std::string name() const = 0;
    virtual int opcode() const = 0;
    virtual int assemble() const = 0;
    virtual void parse(const std::string& line, Ctx& ctx) = 0;
};

class RegInst : public Inst {
protected:
    static constexpr BitField TYPE_FIELD      {"type",            1, 15};
    static constexpr BitField OPCODE_FIELD    {"opcode",          5,  9};
    static constexpr BitField REG_ZERO_FIELD  {"zeroth read reg", 3,  6};
    static constexpr BitField REG_ONE_FIELD   {"first read reg",  3,  3};
    static constexpr BitField REG_WRITE_FIELD {"write reg",       3,  0};

public:
    int lhs = 0; // R0
    int rhs = 0; // R1
    int out = 0; // W

    RegInst() = default;
    RegInst(int out, int lhs, int rhs = 0) : lhs(lhs), rhs(rhs), out(out) {}

    int assemble() const override final {
        return TYPE_FIELD.encode(0)          |
               OPCODE_FIELD.encode(opcode()) |
               REG_ZERO_FIELD.encode(lhs)    |
               REG_ONE_FIELD.encode(rhs)     |
               REG_WRITE_FIELD.encode(out);
    }
};

class BranchInst : public Inst {
protected:
    static constexpr BitField TYPE_FIELD      {"type",            1, 15};
    static constexpr BitField OPCODE_FIELD    {"opcode",          2, 13};
    static constexpr BitField VALUE_HI_FIELD  {"value high",      4,  9};
    static constexpr BitField REG_FIELD       {"read reg",        3,  6};
    static constexpr BitField VALUE_LO_FIELD  {"value low",       6,  0};

public:
    int reg = 0;   // Read register
    int value = 0; // Branch target

    BranchInst() = default;
    BranchInst(int reg, int value) : reg(reg), value(value) {}

    int assemble() const override final {
        return TYPE_FIELD.encode(1)          |
               OPCODE_FIELD.encode(opcode()) |
               VALUE_HI_FIELD.encode(value >> 6) |
               REG_FIELD.encode(reg)         |
               VALUE_LO_FIELD.encode(value & 0x3f);
    }
};

class SubOpInst : public Inst {
protected:
    static constexpr BitField TYPE_FIELD   {"type",      1, 15};
    static constexpr BitField OPCODE_FIELD {"opcode",    2, 13};
    static constexpr BitField SUBOP_FIELD  {"sub-op",    2, 11};
    static constexpr BitField VALUE_HI_FIELD {"value high", 2, 9};
    static constexpr BitField REG_FIELD    {"reg",       3,  6};
    static constexpr BitField VALUE_LO_FIELD {"value low", 6, 0};

public:
    int reg = 0;   // Read/write register
    int subop = 0; // Instruction sub-operation
    int value = 0; // Address or immediate

    SubOpInst() = default;
    SubOpInst(int reg, int subop, int value) : reg(reg), subop(subop), value(value) {}

    int assemble() const override final {
        return TYPE_FIELD.encode(1)           |
               OPCODE_FIELD.encode(opcode())  |
               SUBOP_FIELD.encode(subop)      |
               VALUE_HI_FIELD.encode(value >> 6) |
               REG_FIELD.encode(reg)          |
               VALUE_LO_FIELD.encode(value & 0x3f);
    }
};

class Nop : public RegInst {
public:
    Nop() = default;
    void parse(const std::string& line, Ctx& ctx) override;
    std::string name() const override { return "NOP"; }
    int opcode() const override { return 0x00; }
};

class Add : public RegInst {
public:
    using RegInst::RegInst;
    void parse(const std::string& line, Ctx& ctx) override;
    std::string name() const override { return "ADD"; }
    int opcode() const override { return 0x00; }
};

class Sub : public RegInst {
public:
    using RegInst::RegInst;
    void parse(const std::string& line, Ctx& ctx) override;
    std::string name() const override { return "SUB"; }
    int opcode() const override { return 0x01; }
};

class And : public RegInst {
public:
    using RegInst::RegInst;
    void parse(const std::string& line, Ctx& ctx) override;
    std::string name() const override { return "AND"; }
    int opcode() const override { return 0x02; }
};

class Or : public RegInst {
public:
    using RegInst::RegInst;
    void parse(const std::string& line, Ctx& ctx) override;
    std::string name() const override { return "OR"; }
    int opcode() const override { return 0x03; }
};

class Xor : public RegInst {
public:
    using RegInst::RegInst;
    void parse(const std::string& line, Ctx& ctx) override;
    std::string name() const override { return "XOR"; }
    int opcode() const override { return 0x04; }
};

class Not : public RegInst {
public:
    Not() = default;
    Not(int out, int lhs) : RegInst(out, lhs, 0) {}
    void parse(const std::string& line, Ctx& ctx) override;
    std::string name() const override { return "NOT"; }
    int opcode() const override { return 0x05; }
};

class Lshft : public RegInst {
public:
    using RegInst::RegInst;
    void parse(const std::string& line, Ctx& ctx) override;
    std::string name() const override { return "LSHFT"; }
    int opcode() const override { return 0x06; }
};

class Rshft : public RegInst {
public:
    using RegInst::RegInst;
    void parse(const std::string& line, Ctx& ctx) override;
    std::string name() const override { return "RSHFT"; }
    int opcode() const override { return 0x07; }
};

class Arshft : public RegInst {
public:
    using RegInst::RegInst;
    void parse(const std::string& line, Ctx& ctx) override;
    std::string name() const override { return "ARSHFT"; }
    int opcode() const override { return 0x08; }
};

class Clshft : public RegInst {
public:
    using RegInst::RegInst;
    void parse(const std::string& line, Ctx& ctx) override;
    std::string name() const override { return "CLSHFT"; }
    int opcode() const override { return 0x09; }
};

class Rev : public RegInst {
public:
    Rev() = default;
    Rev(int out, int lhs) : RegInst(out, lhs, 0) {}
    void parse(const std::string& line, Ctx& ctx) override;
    std::string name() const override { return "REV"; }
    int opcode() const override { return 0x0A; }
};

class Slt : public RegInst {
public:
    using RegInst::RegInst;
    void parse(const std::string& line, Ctx& ctx) override;
    std::string name() const override { return "SLT"; }
    int opcode() const override { return 0x0B; }
};

class Slte : public RegInst {
public:
    using RegInst::RegInst;
    void parse(const std::string& line, Ctx& ctx) override;
    std::string name() const override { return "SLTE"; }
    int opcode() const override { return 0x0C; }
};

class Brz : public BranchInst {
public:
    using BranchInst::BranchInst;
    void parse(const std::string& line, Ctx& ctx) override;
    std::string name() const override { return "BRZ"; }
    int opcode() const override { return 0x0; }
};

class Bnz : public BranchInst {
public:
    using BranchInst::BranchInst;
    void parse(const std::string& line, Ctx& ctx) override;
    std::string name() const override { return "BNZ"; }
    int opcode() const override { return 0x1; }
};

class Lw : public SubOpInst {
public:
    static constexpr int SUBOP = 0x0;
    Lw() = default;
    Lw(int reg, int value) : SubOpInst(reg, SUBOP, value) {}
    void parse(const std::string& line, Ctx& ctx) override;
    std::string name() const override { return "LW"; }
    int opcode() const override { return 0x2; }
};

class Sw : public SubOpInst {
public:
    static constexpr int SUBOP = 0x1;
    Sw() = default;
    Sw(int reg, int value) : SubOpInst(reg, SUBOP, value) {}
    void parse(const std::string& line, Ctx& ctx) override;
    std::string name() const override { return "SW"; }
    int opcode() const override { return 0x2; }
};

class Mask : public SubOpInst {
public:
    using SubOpInst::SubOpInst;
    void parse(const std::string& line, Ctx& ctx) override;
    std::string name() const override { return "MASK"; }
    int opcode() const override { return 0x3; }

    static constexpr int AND = 0x0;
    static constexpr int OR  = 0x1;
    static constexpr int XOR = 0x2;
    static constexpr int LI  = 0x3;
};

class MaskAnd : public Mask {
public:
    MaskAnd(int reg, int value) : Mask(reg, AND, value) {}
    void parse(const std::string& line, Ctx& ctx) override;
    std::string name() const override { return "MASK AND"; }
};

class MaskOr : public Mask {
public:
    MaskOr(int reg, int value) : Mask(reg, OR, value) {}
    void parse(const std::string& line, Ctx& ctx) override;
    std::string name() const override { return "MASK OR"; }
};

class MaskXor : public Mask {
public:
    MaskXor(int reg, int value) : Mask(reg, XOR, value) {}
    void parse(const std::string& line, Ctx& ctx) override;
    std::string name() const override { return "MASK XOR"; }
};

class Li : public Mask {
public:
    Li() = default;
    Li(int reg, int value) : Mask(reg, LI, value) {}
    void parse(const std::string& line, Ctx& ctx) override;
    std::string name() const override { return "LI"; }
};

std::unique_ptr<Inst> make_inst(const std::string& opcode);
