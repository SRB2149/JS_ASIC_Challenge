#include "isa.hpp"

#include <iomanip>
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

int main() 
{
    std::vector<std::string> instructions;
    std::string line;

    Ctx ctx;
    while (std::getline(std::cin, line)) {
        line = strip_comments(line);
        std::string rest = line, label;
        take_label(rest, label);
        if (!label.empty()) {
            ctx.line = static_cast<int>(instructions.size());
            ctx.parse_label(label);
        }
        std::istringstream in(rest);
        std::string opcode;
        if (in >> opcode) instructions.push_back(rest);
    }

    std::string output;
    for (size_t i = 0; i < instructions.size(); ++i) 
    {
        ctx.line = static_cast<int>(i + 1);

        std::istringstream in(instructions[i]);
        std::string opcode;

        if (!(in >> opcode)) 
            continue;
        try 
        {
            auto inst = make_inst(opcode);
            inst->parse(instructions[i], ctx);
            std::ostringstream word;
            word << std::hex << std::setw(4) << std::setfill('0')
                 << (inst->assemble() & 0xffff) << "\n";
            output += word.str();
        } catch (const std::exception& e) 
        {
            std::cerr << "line " << i + 1 << ": " << e.what() << "\n";
        }
    }
    std::cout << output;
}
