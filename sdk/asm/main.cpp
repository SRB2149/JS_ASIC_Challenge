#include "isa.hpp"

#include <iostream>
#include <sstream>
#include <string>
#include <vector>

static std::string strip_comments(std::string line) 
{
    auto cut = line.find_first_of("#;");
    if (cut != std::string::npos) line.erase(cut);
    auto slash = line.find("//");
    if (slash != std::string::npos) line.erase(slash);
    return line;
}

static bool take_label(std::string& line, std::string& label) 
{
    std::istringstream in(line);
    std::string token;
    if (!(in >> token) || token.back() != ':') 
        return false;
    label = token;
    line.erase(line.find(token), token.size());
    return true;
}

int main() {
    std::vector<std::string> lines;
    std::string line;
    while (std::getline(std::cin, line)) lines.push_back(strip_comments(line));

    Ctx ctx;
    for (size_t i = 0; i < lines.size(); ++i) {
        ctx.line = static_cast<int>(i + 1);
        std::string rest = lines[i], label;
        if (take_label(rest, label)) ctx.parse_label(label);
    }

    std::string output;
    for (size_t i = 0; i < lines.size(); ++i) {
        ctx.line = static_cast<int>(i + 1);
        std::string rest = lines[i], label;
        take_label(rest, label);
        std::istringstream in(rest);
        std::string opcode;
        if (!(in >> opcode)) continue;
        try {
            auto inst = make_inst(opcode);
            inst->parse(rest, ctx);
            output += std::format("{:04x}\n", inst->assemble() & 0xffff);
        } catch (const std::exception& e) {
            std::cerr << "line " << i + 1 << ": " << e.what() << "\n";
        }
    }
    std::cout << output;
}
