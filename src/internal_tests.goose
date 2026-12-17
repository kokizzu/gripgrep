import .gripgrep;

fn main() {
    if lower_ascii('A') != 'a' || lower_ascii('z') != 'z' {
        print("internal Goose test import failed\n");
        exit(1);
    }
    print("internal Goose test import passed\n");
}
