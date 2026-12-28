# typed: false
# coding: utf-8

describe PDF::Reader::TypeCheck, ".cast_to_int_array!" do
  it "casts each element to an Integer" do
    expect(PDF::Reader::TypeCheck.cast_to_int_array!([7, nil, 3.9, "12"])).to eq([7, 0, 3, 12])
  end

  it "raises MalformedPDFError when an element can't be cast" do
    expect {
      PDF::Reader::TypeCheck.cast_to_int_array!([1, Object.new])
    }.to raise_error(PDF::Reader::MalformedPDFError)
  end
end
