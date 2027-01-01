// Functions shared by the modules.

// A word of a bash command, quoted so that no character in it is special.
def shellQuote(value) {
    "'" + value.toString().replace("'", "'\\''") + "'"
}
