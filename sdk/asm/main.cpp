#include "isa.hpp"

#include <fstream>
#include <iomanip>
#include <iostream>
#include <sstream>
#include <string>
#include <vector>

static std::string strip_comments(std::string line)
{
    auto cut = line.find_first_of("#;");
    if (cut != std::string::npos)
    {
        line.erase(cut);
    }
    auto slash = line.find("//");
    if (slash != std::string::npos)
    {
        line.erase(slash);
    }
    return line;
}

static bool take_label(std::string& line, std::string& label)
{
    std::istringstream in(line);
    std::string token;
    if (!(in >> token) || token.back() != ':')
    {
        return false;
    }
    label = token;
    line.erase(line.find(token), token.size());
    return true;
}

static void print_help(const char* program)
{
    std::cout << "Usage: " << program << " [options] [file...]\n"
              << "Assemble instructions into machine code\n\n"
              << "Options:\n"
              << "  -h, --help   Show this help\n\n"
              << "Reads from stdin when no files are given\n";
}

static void load_stream(std::istream& in, std::vector<std::string>& instructions, Ctx& ctx)
{
    std::string line;
    while (std::getline(in, line))
    {
        line = strip_comments(line);
        std::string rest = line, label;
        take_label(rest, label);
        if (!label.empty())
        {
            ctx.line = static_cast<int>(instructions.size());
            ctx.parse_label(label);
        }
        std::istringstream buffer(rest);
        std::string opcode;
        if (buffer >> opcode)
        {
            instructions.push_back(rest);
        }
    }
}

static bool load_files(const std::vector<std::string>& files,
                       std::vector<std::string>& instructions,
                       Ctx& ctx)
{
    if (files.empty())
    {
        load_stream(std::cin, instructions, ctx);
        return true;
    }
    for (const auto& file : files)
    {
        if (file == "-")
        {
            load_stream(std::cin, instructions, ctx);
            continue;
        }
        std::ifstream in(file);
        if (!in)
        {
            std::cerr << "cannot open file: " << file << "\n";
            return false;
        }
        load_stream(in, instructions, ctx);
    }
    return true;
}

int main(int argc, char** argv)
{
    std::vector<std::string> files;
    for (int i = 1; i < argc; ++i)
    {
        std::string arg = argv[i];
        if (arg == "-h" || arg == "--help")
        {
            print_help(argv[0]);
            return 0;
        }
        if (arg.size() > 1 && arg[0] == '-')
        {
            std::cerr << "unknown option: " << arg << "\n"
                      << "try '" << argv[0] << " -h'\n";
            return 1;
        }
        files.push_back(arg);
    }

    std::vector<std::string> instructions;
    Ctx ctx;
    if (!load_files(files, instructions, ctx))
    {
        return 1;
    }

    std::string output;
    for (size_t i = 0; i < instructions.size(); ++i)
    {
        ctx.line = static_cast<int>(i + 1);

        std::istringstream in(instructions[i]);
        std::string opcode;

        if (!(in >> opcode))
        {
            continue;
        }
        try
        {
            auto inst = make_inst(opcode);
            inst->parse(instructions[i], ctx);
            std::ostringstream word;
            word << std::hex << std::setw(4) << std::setfill('0')
                 << (inst->assemble() & 0xffff) << "\n";
            output += word.str();
        }
        catch (const std::exception& e)
        {
            std::cerr << "line " << i + 1 << ": " << e.what() << "\n";
        }
    }
    std::cout << output;
    return 0;
}
