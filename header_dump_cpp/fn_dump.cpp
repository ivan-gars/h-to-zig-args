#include <clang/AST/ASTConsumer.h>
#include <clang/AST/RecursiveASTVisitor.h>
#include <clang/Basic/SourceManager.h>
#include <clang/Frontend/CompilerInstance.h>
#include <clang/Frontend/FrontendActions.h>
#include <clang/Lex/PPCallbacks.h>
#include <clang/Lex/Preprocessor.h>
#include <clang/Tooling/CompilationDatabase.h>
#include <clang/Tooling/Tooling.h>
#include <llvm/Support/FileSystem.h>
#include <llvm/Support/raw_ostream.h>

#include <algorithm>
#include <map>
#include <memory>
#include <set>
#include <string>
#include <system_error>
#include <utility>
#include <vector>

// INFO: This tool is completely vibed as C++ API wrangling was not the study subject.
// I own up to whatever it does and will accept issues concerning it

using namespace clang;
using namespace clang::tooling;

namespace {

struct ParamInfo {
    std::string name;
    std::string type;
};

struct FunctionInfo {
    std::string            kind;
    std::string            name;
    std::string            decl_name;
    std::string            return_type;
    std::vector<ParamInfo> params;
};

static std::string jsonEscape(llvm::StringRef s) {
    std::string out;
    out.reserve(s.size() + 8);

    for (char c : s) {
        switch (c) {
        case '\\':
            out += "\\\\";
            break;
        case '"':
            out += "\\\"";
            break;
        case '\n':
            out += "\\n";
            break;
        case '\r':
            out += "\\r";
            break;
        case '\t':
            out += "\\t";
            break;
        default:
            out += c;
            break;
        }
    }

    return out;
}

static std::vector<ParamInfo> collectParamsFromFunctionProto(const FunctionProtoType *fnProto) {
    std::vector<ParamInfo> params;
    if (!fnProto)
        return params;

    params.reserve(fnProto->getNumParams());
    for (unsigned i = 0; i < fnProto->getNumParams(); ++i) {
        params.push_back({"", fnProto->getParamType(i).getAsString()});
    }
    return params;
}

std::string detect_clang_resource_dir() {
    const char *cmd = "clang -print-resource-dir";

    FILE *pipe      = popen(cmd, "r");
    if (!pipe) {
        throw std::runtime_error("Failed to run clang");
    }

    std::string result;
    char        buffer[256];

    while (fgets(buffer, sizeof(buffer), pipe) != nullptr) {
        result += buffer;
    }

    int rc = pclose(pipe);
    if (rc != 0) {
        throw std::runtime_error("clang returned non-zero exit code");
    }

    // Trim trailing newline
    while (!result.empty() && (result.back() == '\n' || result.back() == '\r')) {
        result.pop_back();
    }

    if (result.empty()) {
        throw std::runtime_error("clang returned empty resource dir");
    }

    return result;
}

static FunctionProtoTypeLoc findFunctionProtoTypeLoc(TypeLoc tl) {
    while (!tl.isNull()) {
        if (auto fn_tl = tl.getAs<FunctionProtoTypeLoc>())
            return fn_tl;
        tl = tl.getNextTypeLoc();
    }
    return FunctionProtoTypeLoc();
}

static std::vector<ParamInfo> collectParamsFromFunctionProtoLoc(FunctionProtoTypeLoc fn_tl) {
    std::vector<ParamInfo> params;
    if (fn_tl.isNull())
        return params;

    const FunctionProtoType *fn_proto = fn_tl.getTypePtr();
    if (!fn_proto)
        return params;

    params.reserve(fn_proto->getNumParams());

    for (unsigned i = 0; i < fn_proto->getNumParams(); ++i) {
        std::string name;
        std::string type = fn_proto->getParamType(i).getAsString();

        if (ParmVarDecl *p = fn_tl.getParam(i)) {
            name = p->getNameAsString();
            type = p->getType().getAsString();
        }

        params.push_back({std::move(name), std::move(type)});
    }

    return params;
}

class DumpState {
  public:
    std::map<std::string, FunctionInfo> fn_ptr_typedefs;
    std::map<std::string, FunctionInfo> functions;

    // macro_name -> target_identifier
    std::map<std::string, std::string> macro_to_target;

    void addOrReplace(FunctionInfo info) { functions[info.name] = std::move(info); }

    void addTypedef(FunctionInfo info) { fn_ptr_typedefs[info.name] = std::move(info); }

    void addMacroAlias(std::string macro_name, std::string target_name) {
        macro_to_target[std::move(macro_name)] = std::move(target_name);
    }

    const FunctionInfo *findTypedef(const std::string &name) const {
        auto it = fn_ptr_typedefs.find(name);
        if (it == fn_ptr_typedefs.end())
            return nullptr;
        return &it->second;
    }

    std::string resolveAliasTarget(const std::string &name) const {
        std::string           current = name;
        std::set<std::string> seen;

        while (true) {
            auto it = macro_to_target.find(current);
            if (it == macro_to_target.end())
                break;
            if (!seen.insert(current).second)
                break; // cycle
            current = it->second;
        }

        return current;
    }

    std::vector<std::string> aliasesResolvingTo(const std::string &target) const {
        std::vector<std::string> out;
        out.reserve(macro_to_target.size());

        for (const auto &entry : macro_to_target) {
            if (resolveAliasTarget(entry.first) == target) {
                out.push_back(entry.first);
            }
        }

        return out;
    }

    std::string preferredExportNameFor(const FunctionInfo &fn) const {
        // Keep real declarations as-is.
        if (fn.kind != "function_pointer_var" || fn.decl_name.empty())
            return fn.name;

        std::vector<std::string> aliases = aliasesResolvingTo(fn.decl_name);
        if (aliases.empty())
            return fn.name;

        // Prefer outermost aliases: aliases that are not themselves the target of another alias.
        std::set<std::string>    alias_set(aliases.begin(), aliases.end());
        std::vector<std::string> outermost;

        for (const auto &alias : aliases) {
            bool targeted_by_other_alias = false;

            for (const auto &entry : macro_to_target) {
                if (entry.first == alias)
                    continue;
                if (entry.second == alias && alias_set.count(entry.first)) {
                    targeted_by_other_alias = true;
                    break;
                }
            }

            if (!targeted_by_other_alias)
                outermost.push_back(alias);
        }

        if (!outermost.empty()) {
            std::sort(outermost.begin(), outermost.end());
            return outermost.front();
        }

        std::sort(aliases.begin(), aliases.end());
        return aliases.front();
    }

    bool writeJsonToFile(const std::string &path) const {
        std::error_code      ec;
        llvm::raw_fd_ostream os(path, ec, llvm::sys::fs::OF_Text);
        if (ec) {
            llvm::errs() << "Failed to open output file '" << path << "': " << ec.message() << "\n";
            return false;
        }

        os << "{\n  \"functions\": [";

        bool first_fn = true;
        for (const auto &entry : functions) {
            const FunctionInfo &fn            = entry.second;
            const std::string   exported_name = preferredExportNameFor(fn);

            if (!first_fn)
                os << ",";
            first_fn = false;

            os << "\n    {\n";
            os << "      \"kind\": \"" << jsonEscape(fn.kind) << "\",\n";
            os << "      \"name\": \"" << jsonEscape(exported_name) << "\",\n";

            if (!fn.decl_name.empty()) {
                os << "      \"decl_name\": \"" << jsonEscape(fn.decl_name) << "\",\n";
            }

            os << "      \"return_type\": \"" << jsonEscape(fn.return_type) << "\",\n";
            os << "      \"params\": [";

            for (size_t i = 0; i < fn.params.size(); ++i) {
                if (i)
                    os << ",";
                os << "\n        { "
                   << "\"name\": \"" << jsonEscape(fn.params[i].name) << "\", "
                   << "\"type\": \"" << jsonEscape(fn.params[i].type) << "\" }";
            }

            if (!fn.params.empty())
                os << "\n      ";
            os << "]\n";
            os << "    }";
        }

        os << "\n  ]\n}\n";
        return true;
    }
};

class MacroTracker : public PPCallbacks {
  public:
    MacroTracker(SourceManager &sm, DumpState &state) : sm(sm), state(state) {}

    void MacroDefined(const Token &macro_name_tok, const MacroDirective *md) override {
        if (!md)
            return;

        SourceLocation macro_loc = sm.getSpellingLoc(macro_name_tok.getLocation());
        if (!sm.isWrittenInMainFile(macro_loc))
            return;

        IdentifierInfo *macro_ident = macro_name_tok.getIdentifierInfo();
        if (!macro_ident)
            return;

        const MacroInfo *mi = md->getMacroInfo();
        if (!mi)
            return;

        // Ignore function-like macros.
        if (mi->isFunctionLike())
            return;

        // Only accept a single-token replacement list: #define A B
        if (mi->getNumTokens() != 1)
            return;

        const Token &replacement_tok = mi->tokens()[0];
        if (!replacement_tok.is(tok::identifier))
            return;

        IdentifierInfo *target_ident = replacement_tok.getIdentifierInfo();
        if (!target_ident)
            return;

        state.addMacroAlias(macro_ident->getName().str(), target_ident->getName().str());
    }

  private:
    SourceManager &sm;
    DumpState     &state;
};

class FuncVisitor : public RecursiveASTVisitor<FuncVisitor> {
  public:
    FuncVisitor(ASTContext &ctx, DumpState &state) : sm(ctx.getSourceManager()), state(state) {}

    bool VisitFunctionDecl(FunctionDecl *f) {
        if (!f)
            return true;

        if (!sm.isWrittenInMainFile(sm.getSpellingLoc(f->getLocation())))
            return true;

        FunctionInfo info;
        info.kind        = "function_decl";
        info.name        = f->getNameAsString();
        info.decl_name   = "";
        info.return_type = f->getReturnType().getAsString();

        info.params.reserve(f->param_size());
        for (const ParmVarDecl *p : f->parameters()) {
            info.params.push_back({p->getNameAsString(), p->getType().getAsString()});
        }

        state.addOrReplace(std::move(info));
        return true;
    }

    bool VisitTypedefDecl(TypedefDecl *td) {
        if (!td)
            return true;

        if (!sm.isWrittenInMainFile(sm.getSpellingLoc(td->getLocation())))
            return true;

        TypeSourceInfo *tsi = td->getTypeSourceInfo();
        if (!tsi)
            return true;

        TypeLoc              tl    = tsi->getTypeLoc();
        FunctionProtoTypeLoc fn_tl = findFunctionProtoTypeLoc(tl);
        if (fn_tl.isNull())
            return true;

        const FunctionProtoType *fn_proto = fn_tl.getTypePtr();
        if (!fn_proto)
            return true;

        FunctionInfo info;
        info.kind        = "function_pointer_typedef";
        info.name        = td->getNameAsString();
        info.decl_name   = "";
        info.return_type = fn_proto->getReturnType().getAsString();
        info.params      = collectParamsFromFunctionProtoLoc(fn_tl);

        state.addTypedef(std::move(info));
        return true;
    }

    bool VisitVarDecl(VarDecl *v) {
        if (!v)
            return true;

        if (!sm.isWrittenInMainFile(sm.getSpellingLoc(v->getLocation())))
            return true;

        QualType qt = v->getType();

        if (const auto *typedefTy = qt->getAs<TypedefType>()) {
            std::string typedef_name = typedefTy->getDecl()->getNameAsString();
            if (const FunctionInfo *td_info = state.findTypedef(typedef_name)) {
                FunctionInfo info = *td_info;
                info.kind         = "function_pointer_var";
                info.name         = v->getNameAsString();
                info.decl_name    = v->getNameAsString();
                state.addOrReplace(std::move(info));
                return true;
            }
        }

        if (const auto *ptrTy = qt->getAs<PointerType>()) {
            if (const auto *fnProto = ptrTy->getPointeeType()->getAs<FunctionProtoType>()) {
                FunctionInfo info;
                info.kind        = "function_pointer_var";
                info.name        = v->getNameAsString();
                info.decl_name   = v->getNameAsString();
                info.return_type = fnProto->getReturnType().getAsString();
                info.params      = collectParamsFromFunctionProto(fnProto);
                state.addOrReplace(std::move(info));
                return true;
            }
        }

        return true;
    }

  private:
    SourceManager &sm;
    DumpState     &state;
};

class FuncConsumer : public ASTConsumer {
  public:
    FuncConsumer(ASTContext &ctx, DumpState &state) : visitor(ctx, state) {}

    void HandleTranslationUnit(ASTContext &ctx) override { visitor.TraverseDecl(ctx.getTranslationUnitDecl()); }

  private:
    FuncVisitor visitor;
};

class FuncAction : public ASTFrontendAction {
  public:
    explicit FuncAction(DumpState &state) : state(state) {}

    std::unique_ptr<ASTConsumer> CreateASTConsumer(CompilerInstance &ci, llvm::StringRef) override {
        ci.getPreprocessor().addPPCallbacks(std::make_unique<MacroTracker>(ci.getSourceManager(), state));
        return std::make_unique<FuncConsumer>(ci.getASTContext(), state);
    }

  private:
    DumpState &state;
};

class FuncActionFactory : public FrontendActionFactory {
  public:
    explicit FuncActionFactory(DumpState &state) : state(state) {}

    std::unique_ptr<FrontendAction> create() override { return std::make_unique<FuncAction>(state); }

  private:
    DumpState &state;
};

} // namespace

int main(int argc, const char **argv) {
    if (argc != 3) {
        llvm::errs() << "Usage: " << argv[0] << " <header-path> <output-json>\n";
        return 1;
    }

    const std::string header_path       = argv[1];
    const std::string output_path       = argv[2];

    std::string res_dir                 = detect_clang_resource_dir();

    std::vector<std::string> clang_args = {
        "-x",
        "c-header",
        "-std=c11",
        "-resource-dir",
        res_dir,
        "-isystem",
        "/usr/include",
    };

    FixedCompilationDatabase compilations(".", clang_args);
    std::vector<std::string> sources = {header_path};

    ClangTool tool(compilations, sources);

    DumpState         state;
    FuncActionFactory factory(state);

    int rc = tool.run(&factory);
    if (rc != 0)
        return rc;

    if (!state.writeJsonToFile(output_path))
        return 1;

    return 0;
}
