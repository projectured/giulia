# The tests of the reader, the printer and the names in Giulia: the compiler and these tests are a program in a branch of its own.

load_helpers("PreparedStore")

test_programs_after_server([keep_test_files(in(READER_TEST_FILES), first(TEST_PROGRAMS))])
