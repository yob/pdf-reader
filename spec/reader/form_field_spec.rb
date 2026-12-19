# typed: false
# coding: utf-8

describe PDF::Reader::FormField do
  def field(type, flags)
    PDF::Reader::FormField.new("field", type, nil, nil, {}, flags, [])
  end

  def predicates(field)
    [
      :read_only?, :required?, :checkbox?, :radio_button?, :push_button?, :multiline?,
      :password?, :file_select?, :rich_text?, :combo_box?, :list_box?, :editable?,
      :multi_select?
    ].select { |name| field.public_send(name) }
  end

  it "reads the flags every type of field shares" do
    expect(predicates(field(:Sig, 0b11))).to eq([:read_only?, :required?])
  end

  it "tells the kinds of button apart" do
    expect(predicates(field(:Btn, 0))).to eq([:checkbox?])
    expect(predicates(field(:Btn, 0b1000_0000_0000_0000))).to eq([:radio_button?])
    # a push button with the radio flag set is still a push button
    expect(predicates(field(:Btn, 0b1_1000_0000_0000_0000))).to eq([:push_button?])
  end

  it "reads the text field flags" do
    flags = 0b10_0001_0000_0011_0000_0000_0000
    expect(predicates(field(:Tx, flags))).to eq(
      [:multiline?, :password?, :file_select?, :rich_text?]
    )
  end

  it "tells the kinds of choice field apart" do
    expect(predicates(field(:Ch, 0))).to eq([:list_box?])
    expect(predicates(field(:Ch, 0b10_0000_0000_0000_0000_0000))).to eq(
      [:list_box?, :multi_select?]
    )
    expect(predicates(field(:Ch, 0b110_0000_0000_0000_0000))).to eq([:combo_box?, :editable?])
  end

  it "ignores flags that belong to other types of field" do
    all_flags = 0b11_1111_1111_1111_1111_1111_1100

    expect(predicates(field(:Btn, all_flags))).to eq([:push_button?])
    expect(predicates(field(:Tx, all_flags))).to eq(
      [:multiline?, :password?, :file_select?, :rich_text?]
    )
    expect(predicates(field(:Ch, all_flags))).to eq([:combo_box?, :editable?, :multi_select?])
    expect(predicates(field(nil, all_flags))).to eq([])
  end
end
