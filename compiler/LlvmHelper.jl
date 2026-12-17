# The functions in LLVM that the code of a function can call. Each block of code has its own copy of those that it uses.
#
# They work with the machine of the process, whose address is at the start of the program table. The machine holds 12 addresses:
#   1, 2   the free part of the memory: its next byte and its end
#   3      stop(table, fault, first, second)             ends the run; it never returns
#   4      allocate(table, size)                         gives memory when the free part is too small, or ends the run
#   5      grow(table, array, size)                      gives an array room for more elements of a size
#   6      copy(table, array, size)                      gives a new array with the same elements
#   7      make_text(table, array)                       gives a text with the bytes of an array
#   8      compare(bytes, other_bytes, count)            gives 0 when the bytes are equal
#   9      find_c_function(table, slot, library, name)   gives the address of a C function, or ends the run
# Only the code for a traced run uses the last three:
#   10     start_call(table, call, slot, arguments, result)   gives the table for the calls in this one
#   11     end_call(table, call)                         after the result is at its address
#   12     note_write(table, object, index, type)        after a write into an array or a struct
# `runtime/Machine.c` has these functions.

# Functions of the C library must not be called, because the code can hold no address. A function with a large frame touches
# each page of it, so that a full stack always reaches the pages without access at its end.
const LLVM_ATTRIBUTES = "attributes #0 = { nounwind \"no-builtins\" \"probe-stack\"=\"inline-asm\" }\n"

# Why a run ended. `runtime/Machine.c` has the same numbers.
const FAULT_ERROR = 1                        # `error(text)`; the first number is the address of the text
const FAULT_INDEX = 2                        # the index, and the number of elements
const FAULT_DIVISION = 3
const FAULT_NUMBER = 4                       # the number that does not fit
const FAULT_EMPTY_ARRAY = 5                  # `pop!` of an array without elements

const HELPER_STOP = 1
const HELPER_CHECK = 2
const HELPER_CHECK_INDEX = 3
const HELPER_ALLOCATE = 4
const HELPER_MAKE_ARRAY = 5
const HELPER_ADD_ELEMENT = 6
const HELPER_REMOVE_ELEMENT = 7
const HELPER_COPY_ARRAY = 8
const HELPER_MAKE_TEXT = 9
const HELPER_EQUAL_TEXTS = 10
const HELPER_SHIFT_LEFT = 11
const HELPER_SHIFT_RIGHT = 12
const HELPER_START_CALL = 13
const HELPER_END_CALL = 14
const HELPER_NOTE_WRITE = 15
const HELPER_COUNT = 15

function get_helper_name(helper::Int)
    names = ["@stop", "@check", "@check_index", "@allocate", "@make_array", "@add_element", "@remove_element", "@copy_array", "@make_text",
             "@equal_texts", "@shift_left", "@shift_right", "@start_call", "@end_call", "@note_write"]
    return names[helper]
end

# The helpers that a helper calls.
function get_needed_helpers(helper::Int)
    if helper == HELPER_CHECK
        return [HELPER_STOP]
    elseif helper == HELPER_CHECK_INDEX || helper == HELPER_REMOVE_ELEMENT
        return [HELPER_CHECK, HELPER_STOP]
    elseif helper == HELPER_MAKE_ARRAY
        return [HELPER_ALLOCATE]
    end
    return Int[]
end

function write_helper(helper::Int)::String
    if helper == HELPER_STOP
        return write_stop_helper()
    elseif helper == HELPER_CHECK
        return write_check_helper()
    elseif helper == HELPER_CHECK_INDEX
        return write_check_index_helper()
    elseif helper == HELPER_ALLOCATE
        return write_allocate_helper()
    elseif helper == HELPER_MAKE_ARRAY
        return write_make_array_helper()
    elseif helper == HELPER_ADD_ELEMENT
        return write_add_element_helper()
    elseif helper == HELPER_REMOVE_ELEMENT
        return write_remove_element_helper()
    elseif helper == HELPER_COPY_ARRAY
        return write_copy_array_helper()
    elseif helper == HELPER_MAKE_TEXT
        return write_make_text_helper()
    elseif helper == HELPER_EQUAL_TEXTS
        return write_equal_texts_helper()
    elseif helper == HELPER_SHIFT_LEFT
        return write_shift_left_helper()
    elseif helper == HELPER_SHIFT_RIGHT
        return write_shift_right_helper()
    end
    return write_trace_helper(helper)
end

# The lines that read an address of the machine into `%f`.
function read_machine(place::Int)
    return combine_texts(["  %m = load ptr, ptr %table\n  %e = getelementptr ptr, ptr %m, i64 ", make_number_text(place - 1), "\n  %f = load ptr, ptr %e\n"])
end

function write_stop_helper()
    return combine_texts(["define internal void @stop(ptr %table, i64 %fault, i64 %first, i64 %second) cold noinline noreturn #0 {\n", read_machine(3),
        "  call void %f(ptr %table, i64 %fault, i64 %first, i64 %second)\n  unreachable\n}\n"])
end

function write_check_helper()
    return "define internal void @check(ptr %table, i1 %is_good, i64 %fault, i64 %first, i64 %second) alwaysinline #0 {
  br i1 %is_good, label %good, label %bad
bad:
  call void @stop(ptr %table, i64 %fault, i64 %first, i64 %second)
  unreachable
good:
  ret void
}
"
end

function write_check_index_helper()
    return combine_texts(["define internal void @check_index(ptr %table, i64 %index, i64 %count) alwaysinline #0 {
  %place = sub i64 %index, 1
  %is_good = icmp ult i64 %place, %count
  call void @check(ptr %table, i1 %is_good, i64 ", make_number_text(FAULT_INDEX), ", i64 %index, i64 %count)
  ret void
}
"])
end

# Each piece of memory starts at a multiple of 8.
function write_allocate_helper()
    return combine_texts(["define internal ptr @allocate(ptr %table, i64 %size) alwaysinline #0 {
  %machine = load ptr, ptr %table
  %next = load ptr, ptr %machine
  %end_address = getelementptr ptr, ptr %machine, i64 1
  %end = load ptr, ptr %end_address
  %large = add i64 %size, 7
  %rounded = and i64 %large, -8
  %after = getelementptr i8, ptr %next, i64 %rounded
  %is_full = icmp ugt ptr %after, %end
  br i1 %is_full, label %full, label %free
full:
", read_machine(4), "  %memory = call ptr %f(ptr %table, i64 %rounded)
  ret ptr %memory
free:
  store ptr %after, ptr %machine
  ret ptr %next
}
"])
end

# An array has three numbers: the address of its elements, how many there are, and how many have room.
function write_make_array_helper()
    return "define internal ptr @make_array(ptr %table, i64 %count, i64 %size) alwaysinline #0 {
  %elements_size = mul i64 %count, %size
  %elements = call ptr @allocate(ptr %table, i64 %elements_size)
  %array = call ptr @allocate(ptr %table, i64 24)
  store ptr %elements, ptr %array
  %count_address = getelementptr i64, ptr %array, i64 1
  store i64 %count, ptr %count_address
  %room_address = getelementptr i64, ptr %array, i64 2
  store i64 %count, ptr %room_address
  ret ptr %array
}
"
end

# Give an array one more element without a value. Return its place, counted from 0.
function write_add_element_helper()
    return combine_texts(["define internal i64 @add_element(ptr %table, ptr %array, i64 %size) alwaysinline #0 {
  %count_address = getelementptr i64, ptr %array, i64 1
  %count = load i64, ptr %count_address
  %room_address = getelementptr i64, ptr %array, i64 2
  %room = load i64, ptr %room_address
  %is_full = icmp eq i64 %count, %room
  br i1 %is_full, label %full, label %free
full:
", read_machine(5), "  call void %f(ptr %table, ptr %array, i64 %size)
  br label %free
free:
  %new_count = add i64 %count, 1
  store i64 %new_count, ptr %count_address
  ret i64 %count
}
"])
end

# Take the last element out of an array. Its value stays in the memory until the next change of the array. Return its place.
function write_remove_element_helper()
    return combine_texts(["define internal i64 @remove_element(ptr %table, ptr %array) alwaysinline #0 {
  %count_address = getelementptr i64, ptr %array, i64 1
  %count = load i64, ptr %count_address
  %is_good = icmp ne i64 %count, 0
  call void @check(ptr %table, i1 %is_good, i64 ", make_number_text(FAULT_EMPTY_ARRAY), ", i64 0, i64 0)
  %place = sub i64 %count, 1
  store i64 %place, ptr %count_address
  ret i64 %place
}
"])
end

function write_copy_array_helper()
    return combine_texts(["define internal ptr @copy_array(ptr %table, ptr %array, i64 %size) alwaysinline #0 {\n", read_machine(6),
        "  %copy = call ptr %f(ptr %table, ptr %array, i64 %size)\n  ret ptr %copy\n}\n"])
end

function write_make_text_helper()
    return combine_texts(["define internal ptr @make_text(ptr %table, ptr %array) alwaysinline #0 {\n", read_machine(7),
        "  %text = call ptr %f(ptr %table, ptr %array)\n  ret ptr %text\n}\n"])
end

function write_equal_texts_helper()
    return combine_texts(["define internal i1 @equal_texts(ptr %table, ptr %text, ptr %other) alwaysinline #0 {
  %count = load i64, ptr %text
  %other_count = load i64, ptr %other
  %is_possible = icmp eq i64 %count, %other_count
  br i1 %is_possible, label %same_count, label %different
same_count:
", read_machine(8), "  %bytes = getelementptr i8, ptr %text, i64 8
  %other_bytes = getelementptr i8, ptr %other, i64 8
  %order = call i32 %f(ptr %bytes, ptr %other_bytes, i64 %count)
  %is_equal = icmp eq i32 %order, 0
  ret i1 %is_equal
different:
  ret i1 false
}
"])
end

# A shift to the left. For a negative distance, it is a shift to the right, where the highest bit of a signed number fills the new bits.
function write_shift_left_helper()
    return "define internal i64 @shift_left(i64 %value, i64 %distance, i1 %is_signed) alwaysinline #0 {
  %is_left = icmp ult i64 %distance, 64
  %left_distance = select i1 %is_left, i64 %distance, i64 0
  %left = shl i64 %value, %left_distance
  %other = sub i64 0, %distance
  %is_right = icmp ult i64 %other, 64
  %right_distance = select i1 %is_right, i64 %other, i64 63
  %signed_right = ashr i64 %value, %right_distance
  %zero_right = lshr i64 %value, %right_distance
  %unsigned_right = select i1 %is_right, i64 %zero_right, i64 0
  %right = select i1 %is_signed, i64 %signed_right, i64 %unsigned_right
  %is_negative = icmp slt i64 %distance, 0
  %outside = select i1 %is_negative, i64 %right, i64 0
  %result = select i1 %is_left, i64 %left, i64 %outside
  ret i64 %result
}
"
end

# A shift to the right that fills the new bits with 0. For a negative distance, it is a shift to the left.
function write_shift_right_helper()
    return "define internal i64 @shift_right(i64 %value, i64 %distance) alwaysinline #0 {
  %is_right = icmp ult i64 %distance, 64
  %right_distance = select i1 %is_right, i64 %distance, i64 0
  %right = lshr i64 %value, %right_distance
  %other = sub i64 0, %distance
  %is_left = icmp ult i64 %other, 64
  %left_distance = select i1 %is_left, i64 %other, i64 0
  %shifted = shl i64 %value, %left_distance
  %left = select i1 %is_left, i64 %shifted, i64 0
  %result = select i1 %is_right, i64 %right, i64 %left
  ret i64 %result
}
"
end

function write_trace_helper(helper::Int)
    if helper == HELPER_START_CALL
        return combine_texts(["define internal ptr @start_call(ptr %table, ptr %call, i64 %slot, ptr %arguments, ptr %result) alwaysinline #0 {\n",
            read_machine(10), "  %inner_table = call ptr %f(ptr %table, ptr %call, i64 %slot, ptr %arguments, ptr %result)\n  ret ptr %inner_table\n}\n"])
    elseif helper == HELPER_END_CALL
        return combine_texts(["define internal void @end_call(ptr %table, ptr %call) alwaysinline #0 {\n", read_machine(11),
            "  call void %f(ptr %table, ptr %call)\n  ret void\n}\n"])
    end
    return combine_texts(["define internal void @note_write(ptr %table, ptr %object, i64 %index, i64 %type) alwaysinline #0 {\n", read_machine(12),
        "  call void %f(ptr %table, ptr %object, i64 %index, i64 %type)\n  ret void\n}\n"])
end
