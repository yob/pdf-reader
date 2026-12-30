# typed: false
# coding: utf-8

describe PDF::Reader::CMap do

  describe "#initialize" do
    context "initialized with malformed cmap data" do
      let(:map) do
        PDF::Reader::CMap.from_string(<<-CMAP)
          /CIDInit /ProcSet findresource begin
          12 dict begin
          begincmap
          1 beginbfrange
          123 456 789
          endbfrange
          endcmap
          CMapName currentdict /CMap defineresource pop
          end
          end
        CMAP
      end

      it "gracefully handles invalid data without crashing" do
        # Should not crash, may silently ignore invalid data
        expect { map }.not_to raise_error
      end
    end
  end

  describe "the add methods" do
    let(:map) do
      PDF::Reader::CMap.new.tap do |cmap|
        cmap.add_codespace("\x00".b, "\x80".b)
        cmap.add_codespace("\x81\x40".b, "\x9F\xFC".b)
        cmap.add_bfchar(0x8140, [0x3000])
        cmap.add_bfrange(0x41, 0x5A, [0x41])
        cmap.add_cidchar(0x41, 1000)
        cmap.add_cidrange(0x8140, 0x9FFC, 633)
      end
    end

    it "build a CMap that unpacks, decodes and maps codes to CIDs" do
      expect(map.unpack("\x41\x81\x40\x42".b)).to eq([0x41, 0x8140, 0x42])
      expect(map.decode(0x8140)).to eq([0x3000])
      expect(map.decode(0x42)).to eq([0x42])
      expect(map.cid(0x41)).to eq(1000)
      expect(map.cid(0x8141)).to eq(634)
    end

    it "give the same results once the CMap is finished" do
      unpacked = map.unpack("\x41\x81\x40\x42".b)
      decoded = [map.decode(0x8140), map.decode(0x42)]
      map.finish
      expect(map.unpack("\x41\x81\x40\x42".b)).to eq(unpacked)
      expect([map.decode(0x8140), map.decode(0x42)]).to eq(decoded)
    end

    it "can't change a finished CMap" do
      map.finish
      expect(map).to be_finished
      expect { map.add_bfchar(0x42, [0x43]) }.to raise_error(ArgumentError)
      expect(map.decode(0x42)).to eq([0x42])
    end

    it "decodes codes added after an earlier decode, until the CMap is finished" do
      expect(map.decode(0x5B)).to eq([])
      map.add_bfrange(0x5B, 0x5B, [0x5B])
      expect(map.decode(0x5B)).to eq([0x5B])
    end

    it "ignores codespace ranges whose codes differ in length, or are over 4 bytes" do
      cmap = PDF::Reader::CMap.new
      cmap.add_codespace("\x00".b, "\xFF\xFF".b)
      cmap.add_codespace("\x00\x00\x00\x00\x00".b, "\xFF\xFF\xFF\xFF\xFF".b)
      expect(cmap.unpack("\x00\x41".b)).to eq([0x00, 0x41])
    end

    it "ignores backwards and empty bfranges" do
      cmap = PDF::Reader::CMap.new
      cmap.add_bfrange(0x05, 0x01, [0x41])
      cmap.add_bfrange(0x01, 0x05, [])
      expect(cmap.size).to eq(0)
    end
  end

  describe "#decode" do
    context "cmap with bfchar" do
      let(:map) do
        filename = File.dirname(__FILE__) + "/../data/cmap_with_bfchar.txt"
        PDF::Reader::CMap.from_string(File.binread(filename))
      end

      it "correctly loads character mapping" do
        expect(map.size).to        eq(9)
        expect(map.decode(0x1)).to eq([0x48])
        expect(map.decode(0x2)).to eq([0x65])
        expect(map.decode(0x9)).to eq([0x73])
      end
    end

    context "cmap with bfchar that converts a charatcer to a unicode codepoint" do
      let(:map) do
        filename = File.dirname(__FILE__) + "/../data/cmap_with_bfchar.txt"
        PDF::Reader::CMap.from_string(File.binread(filename))
      end

      it "correctly loads character mapping" do
        expect(map.decode(0x1)).to eq([0x48])
        expect(map.decode(0x2)).to eq([0x65])
        expect(map.decode(0x9)).to eq([0x73])
      end
    end

    context "cmap with bfchar and bfrange" do
      let(:map) do
        filename = File.dirname(__FILE__) + "/../data/cmap_with_bfrange.txt"
        PDF::Reader::CMap.from_string(File.binread(filename))
      end

      it "correctly loads character mapping" do
        expect(map.decode(0x16C9)).to eq([0x4F38]) # mapped with the bfchar operator
        expect(map.decode(0x0003)).to eq([0x0020]) # mapped with the bfrange operator
        expect(map.decode(0x0004)).to eq([0x0020+1]) # mapped with the bfrange operator
        expect(map.decode(0x0005)).to eq([0x0020+2]) # mapped with the bfrange operator
      end
    end

    context "cmap with bfrange and some indentation" do
      let(:map) do
        filename = File.dirname(__FILE__) + "/../data/cmap_with_bfrange_two.txt"
        PDF::Reader::CMap.from_string(File.binread(filename))
      end

      it "correctly loads character mapping" do
        expect(map.decode(0x0100)).to eq([0x0100]) # mapped with the bfrange operator
        expect(map.decode(0xDE00)).to eq([0xDE00]) # mapped with the bfrange operator
      end
    end

    context "cmap with array version of bfrange" do
      let(:map) do
        filename = File.dirname(__FILE__) + "/../data/cmap_with_bfrange_three.txt"
        PDF::Reader::CMap.from_string(File.binread(filename))
      end

      it "correctly loads character mapping" do
        expect(map.size).to eql(256)
        expect(map.decode(0x00)).to eq([0xfffd]) # mapped with the bfrange operator
        expect(map.decode(0x01)).to eq([0x0050]) # mapped with the bfrange operator
        expect(map.decode(0x03)).to eq([0x0067]) # mapped with the bfrange operator
        expect(map.decode(0x08)).to eq([0x0073]) # mapped with the bfrange operator
      end
    end

    context "when endbfrange is not on a dedicated line" do
      let(:map) do
        filename = File.dirname(__FILE__) + "/../data/cmap_with_bfrange_four.txt"
        PDF::Reader::CMap.from_string(File.binread(filename))
      end

      it "correctly loads a cmap" do
        expect(map.size).to eql(3)
        expect(map.decode(0x61)).to eq([0x61]) # mapped with the bfrange operator
        expect(map.decode(0x62)).to eq([0x62]) # mapped with the bfrange operator
        expect(map.decode(0x63)).to eq([0x63]) # mapped with the bfrange operator
      end
    end

    context "cmap with bfchar and ligatures" do
      let(:map) do
        filename = File.dirname(__FILE__) + "/../data/cmap_with_ligatures.txt"
        PDF::Reader::CMap.from_string(File.binread(filename))
      end

      it "correctly loads character mapping" do
        expect(map.decode(0x00B7)).to eql([0x2019])
        expect(map.decode(0x00C0)).to eql([0x66, 0x69])
        expect(map.decode(0x00C1)).to eql([0x66, 0x6C])
      end
    end

    context "cmap with bfchar and surrogate pairs" do
      let(:map) do
        filename = File.dirname(__FILE__) + "/../data/cmap_with_surrogate_pairs.txt"
        PDF::Reader::CMap.from_string(File.binread(filename))
      end

      it "correctly loads character mapping" do
        expect(map.decode(0x0502)).to eql([0x03D1])
        expect(map.decode(0x0C09)).to eql([0x1D6FD])
        expect(map.decode(0x0723)).to eql([0x1D434])
        expect(map.decode(0x0C23)).to eql([0x1D717])
        expect(map.decode(0x0526)).to eql([0x20D7])
        expect(map.decode(0x072B)).to eql([0x1D43C])
        expect(map.decode(0x122C)).to eql([0xFFFD])
      end
    end

    context "cmap with bfchar with surrogate pairs and ligatures" do
      let(:map) do
        filename = File.dirname(__FILE__) + "/../data/cmap_with_multiple_surrogate_pairs.txt"
        PDF::Reader::CMap.from_string(File.binread(filename))
      end

      it "correctly loads character mapping" do
        expect(map.decode(0x0BC9)).to eql([0x1D443, 0x1D443])
      end
    end

    context "cmap with bfrange containing > 255 characters" do
      let(:map) do
        filename = File.dirname(__FILE__) + "/../data/cmap_with_large_bfrange.txt"
        PDF::Reader::CMap.from_string(File.binread(filename))
      end

      it "correctly loads character mapping" do
        expect(map.decode(0x00B7)).to eql([0x00B7])
        expect(map.decode(0x00C0)).to eql([0x00C0])
        expect(map.decode(0x00C1)).to eql([0x00C1])
      end
    end

    context "cmap with a bfrange spanning over a million codes via a surrogate pair" do
      # A single line like this covers U+10000..U+10FFFF. Ranges are stored
      # rather than expanded, so this must stay cheap and resolve on demand.
      let(:map) do
        PDF::Reader::CMap.from_string(<<-CMAP)
          begincmap
          1 beginbfrange
          <D800DC00> <DBFFDFFF> <0041>
          endbfrange
          endcmap
        CMAP
      end

      it "resolves codes on demand without expanding the range" do
        expect(map.size).to eq(0x10FFFF - 0x10000 + 1)
        expect(map.decode(0x10000)).to eq([0x41])
        expect(map.decode(0x10001)).to eq([0x42])
        expect(map.decode(0x10FFFF)).to eq([0x41 + 0xFFFFF])
        expect(map.decode(0x0FFFF)).to eq([]) # just below the range
      end
    end

    context "cmap with bfchar and surrogate pairs, where the surrogate pair starts with D800" do
      let(:map) do
        filename = File.dirname(__FILE__) + "/../data/cmap_with_surrogate_pairs_on_boundary.txt"
        PDF::Reader::CMap.from_string(File.binread(filename))
      end

      it "correctly loads character mapping" do
        expect(map.size).to           eq(27)
        expect(map.decode(0x0)).to    eq([0x10102])
        expect(map.decode(0xB)).to    eq([0x28]) # mapped with the bfrange operator
        expect(map.decode(0x1E)).to   eq([0x3B])
        expect(map.decode(0x0194)).to eq([0x25CF])
      end
    end

    context "cmap with bfrange and surrogate pairs, where the surrogate pair starts with D800" do
      let(:map) do
        PDF::Reader::CMap.from_string(<<-CMAP)
          /CIDInit /ProcSet findresource begin
          12 dict begin
          begincmap
          1 beginbfrange
          <0001> <0002> <D800>
          endbfrange
          endcmap
          CMapName currentdict /CMap defineresource pop
          end
          end
        CMAP
      end

      it "skips ranges that start with an incomplete surrogate pair" do
        expect(map.size).to eq(0)
        expect(map.decode(0x0001)).to eq([])
        expect(map.decode(0x0002)).to eq([])
      end
    end

    context "cmap with 2-byte source codes in the D800 to DBFF range" do
      let(:map) do
        PDF::Reader::CMap.from_string(<<-CMAP)
          begincmap
          1 beginbfchar
          <D800> <4E00>
          endbfchar
          1 beginbfrange
          <D7FE> <D801> <5000>
          endbfrange
          endcmap
        CMAP
      end

      it "maps those codes" do
        expect(map.decode(0xD800)).to eq([0x4E00])
        expect(map.decode(0xD7FE)).to eq([0x5000])
        expect(map.decode(0xD801)).to eq([0x5003])
      end
    end

    context "cmap with bfchar and a surrogate codepoint that's missing its pair" do
      let(:map) do
        filename = File.dirname(__FILE__) + "/../data/cmap_with_invalid_surrogate_pair.txt"
        PDF::Reader::CMap.from_string(File.binread(filename))
      end

      it "correctly loads character mapping" do
        expect(map.size).to           eq(17)
        expect(map.decode(0x6)).to    eq([0x43])
        expect(map.decode(0x01E1)).to eq([0x2C])
        expect(map.decode(0x0AC9)).to eq([]) # surrogate codepoint missing its pair, so unmapped
      end
    end

    context "bfrange type one with a two codepoint destination" do
      let(:map) do
        PDF::Reader::CMap.from_string(<<-CMAP)
          /CIDInit /ProcSet findresource begin
          12 dict begin
          begincmap
          1 beginbfrange
          <0004> <0005> <0066006C>
          endbfrange
          endcmap
          CMapName currentdict /CMap defineresource pop
          end
          end
        CMAP
      end

      it "keeps the leading codepoints and increments the last one" do
        expect(map.decode(0x0004)).to eq([0x66, 0x6C])
        expect(map.decode(0x0005)).to eq([0x66, 0x6D])
      end
    end

    context "bfrange type one with a three codepoint destination" do
      let(:map) do
        PDF::Reader::CMap.from_string(<<-CMAP)
          /CIDInit /ProcSet findresource begin
          12 dict begin
          begincmap
          1 beginbfrange
          <0004> <0004> <006600660069>
          endbfrange
          endcmap
          CMapName currentdict /CMap defineresource pop
          end
          end
        CMAP
      end

      it "keeps every codepoint of a destination longer than two" do
        expect(map.decode(0x0004)).to eq([0x66, 0x66, 0x69])
      end
    end

    context "bfrange type one with a nil start code" do
      let(:map) do
        PDF::Reader::CMap.from_string(<<-CMAP)
          /CIDInit /ProcSet findresource begin
          12 dict begin
          begincmap
          1 beginbfrange
          <> <0003> <1234>
          endbfrange
          endcmap
          CMapName currentdict /CMap defineresource pop
          end
          end
        CMAP
      end

      it "skips the range" do
        expect(map.size).to eq(0)
      end
    end

    context "bfrange type one with a nil end code" do
      let(:map) do
        PDF::Reader::CMap.from_string(<<-CMAP)
          /CIDInit /ProcSet findresource begin
          12 dict begin
          begincmap
          1 beginbfrange
          <0001> <> <1234>
          endbfrange
          endcmap
          CMapName currentdict /CMap defineresource pop
          end
          end
        CMAP
      end

      it "skips the range" do
        expect(map.size).to eq(0)
      end
    end

    context "bfrange type two where the array is shorter than the range" do
      let(:map) do
        PDF::Reader::CMap.from_string(<<-CMAP)
          /CIDInit /ProcSet findresource begin
          12 dict begin
          begincmap
          1 beginbfrange
          <0001> <0005> [<0041> <0042>]
          endbfrange
          endcmap
          CMapName currentdict /CMap defineresource pop
          end
          end
        CMAP
      end

      it "maps the parts of the range that are fouind in the array, skips the rest" do
        expect(map.decode(0x0001)).to eq([0x0041])
        expect(map.decode(0x0002)).to eq([0x0042])
        expect(map.decode(0x0003)).to eq([])
        expect(map.decode(0x0004)).to eq([])
        expect(map.decode(0x0005)).to eq([])
      end
    end

    context "cmap with PostScript def keywords inside dictionary blocks" do
      let(:map) do
        PDF::Reader::CMap.from_string(<<-CMAP)
          /CIDInit /ProcSet findresource begin
          12 dict begin
          begincmap
          /CIDSystemInfo << /Registry (TestFont+0) def /Ordering (T1UV) def /Supplement 0 def >> def
          /CMapName /TestFont+0 def
          1 begincodespacerange
          <00> <FF>
          endcodespacerange
          3 beginbfchar
          <01> <0041>
          <02> <0042>
          <03> <0043>
          endbfchar
          endcmap
        CMAP
      end

      it "correctly loads character mapping" do
        expect(map.size).to eq(3)
        expect(map.decode(0x01)).to eq([0x0041])
        expect(map.decode(0x02)).to eq([0x0042])
        expect(map.decode(0x03)).to eq([0x0043])
      end
    end

    context "initialized with an empty string" do
      let(:map) { PDF::Reader::CMap.from_string("") }

      it "inits without error but has no mappings and decode returns empty arrays" do
        expect(map.size).to eq(0)
        expect(map.decode(1)).to eq([])
      end

      it "returns empty array for nil input" do
        expect(map.decode(nil)).to eq([])
      end
    end

    context "with Identity-H" do
      let(:map) { PDF::Reader::CMap.predefined(:"Identity-H") }

      it "decodes each 2 byte code as the codepoint with the same value" do
        expect(map.decode(0x3042)).to eq([0x3042])
      end
    end

    context "with a predefined Unicode CMap like UniJIS-UCS2-H" do
      let(:map) { PDF::Reader::CMap.predefined(:"UniJIS-UCS2-H") }

      it "decodes each 2 byte code as the codepoint with the same value" do
        expect(map.decode(0x8ACB)).to eq([0x8ACB]) # 請
      end
    end

    context "with 90ms-RKSJ-H, a predefined CMap that uses Shift-JIS codes" do
      let(:map) { PDF::Reader::CMap.predefined(:"90ms-RKSJ-H") }

      it "decodes 1 and 2 byte codes as Shift-JIS" do
        expect(map.decode(0x41)).to eq([0x41]) # A
        expect(map.decode(0xA6)).to eq([0xFF66]) # ｦ, a half width katakana
        expect(map.decode(0x90BF)).to eq([0x8ACB]) # 請
      end

      it "decodes Microsoft's extensions to Shift-JIS" do
        expect(map.decode(0x8740)).to eq([0x2460]) # ①, an NEC extension
      end

      it "returns an empty array for codes in its codespace that Shift-JIS doesn't define" do
        expect(map.decode(0x80)).to eq([])
        expect(map.decode(0xA0)).to eq([])
      end
    end

    context "with 90ms-RKSJ-V" do
      let(:map) { PDF::Reader::CMap.predefined(:"90ms-RKSJ-V") }

      it "decodes codes like 90ms-RKSJ-H" do
        expect(map.decode(0x90BF)).to eq([0x8ACB]) # 請
      end
    end

    context "with GBK2K-H, a predefined CMap that uses GB18030 codes" do
      let(:map) { PDF::Reader::CMap.predefined(:"GBK2K-H") }

      it "decodes 1 and 2 byte codes as GB18030" do
        expect(map.decode(0x41)).to eq([0x41]) # A
        expect(map.decode(0xB7A2)).to eq([0x53D1]) # 发
      end

      it "doesn't decode 4 byte codes, as there are too many to transcode up front" do
        expect(map.decode(0x81308130)).to eq([])
      end
    end

    context "with KSCms-UHC-HW-H, a predefined CMap that uses Unified Hangul Code codes" do
      let(:map) { PDF::Reader::CMap.predefined(:"KSCms-UHC-HW-H") }

      it "decodes 1 and 2 byte codes as CP949" do
        expect(map.decode(0x41)).to eq([0x41]) # A
        expect(map.decode(0xC7D1)).to eq([0xD55C]) # 한
      end
    end

    context "with a predefined legacy CMap we can't decode, like CNS-EUC-H" do
      let(:map) { PDF::Reader::CMap.predefined(:"CNS-EUC-H") }

      it "doesn't decode codes, as Ruby can't transcode EUC-TW" do
        expect(map.decode(0xE0F5)).to eq([]) # 發 in EUC-TW
      end
    end

    context "with CMap data passed to CMap.new, which is deprecated" do
      let(:data) { "1 beginbfchar <01> <0041> endbfchar" }

      it "warns and still decodes the data" do
        map = nil
        expect { map = PDF::Reader::CMap.new(data) }.to output(/deprecated/).to_stderr
        expect(map.decode(0x01)).to eq([0x41])
      end
    end
  end

  describe "#unpack" do
    context "with 1 and 2 byte codespace ranges" do
      let(:map) do
        PDF::Reader::CMap.from_string(<<-CMAP)
          2 begincodespacerange
          <00> <80>
          <8140> <9FFC>
          endcodespacerange
        CMAP
      end

      it "reads each code with the length of the range it falls in" do
        expect(map.unpack("\x41\x81\x40\x42".b)).to eq([0x41, 0x8140, 0x42])
      end

      it "compares each byte with the range, not the whole code" do
        # 0x9020 is between 0x8140 and 0x9FFC, but its second byte is below 0x40
        expect(map.unpack("\x90\x20".b)).to eq([0x90, 0x20])
      end
    end

    context "with the identity CMap" do
      let(:map) { PDF::Reader::CMap.predefined(nil) }

      it "reads 2 byte codes and drops a trailing odd byte" do
        expect(map.unpack("\x00\x41\x30\x42\x7F".b)).to eq([0x41, 0x3042])
      end
    end

    context "with a predefined Unicode CMap like UniJIS-UCS2-H" do
      let(:map) { PDF::Reader::CMap.predefined(:"UniJIS-UCS2-H") }

      it "reads 2 byte codes" do
        expect(map.unpack("\x8A\xCB\x41\x42".b)).to eq([0x8ACB, 0x4142])
      end
    end

    context "with 90ms-RKSJ-H, a predefined CMap that uses Shift-JIS codes" do
      let(:map) { PDF::Reader::CMap.predefined(:"90ms-RKSJ-H") }

      it "reads 1 byte codes for ASCII and half width katakana, and 2 byte codes for kanji" do
        expect(map.unpack("\x41\x90\xBF\xA6\x42".b)).to eq([0x41, 0x90BF, 0xA6, 0x42])
      end
    end

    context "with GBK2K-H, a predefined CMap that uses GB18030 codes" do
      let(:map) { PDF::Reader::CMap.predefined(:"GBK2K-H") }

      it "reads 1, 2 and 4 byte codes" do
        expect(map.unpack("\x41\xB7\xA2\x81\x30\x81\x30".b)).to eq([0x41, 0xB7A2, 0x81308130])
      end
    end

    context "with a predefined legacy CMap we can't decode, like CNS-EUC-H" do
      let(:map) { PDF::Reader::CMap.predefined(:"CNS-EUC-H") }

      it "reads 1, 2 and 4 byte codes from Adobe's codespace ranges" do
        expect(map.unpack("\xE0\xF5\x41\x8E\xA2\xA1\xA1".b)).to eq([0xE0F5, 0x41, 0x8EA2A1A1])
      end
    end

    context "with no codespace ranges" do
      let(:map) { PDF::Reader::CMap.from_string("") }

      it "reads 1 byte codes" do
        expect(map.unpack("\x00\x41".b)).to eq([0x00, 0x41])
      end
    end
  end

  describe "#cid" do
    context "with cidrange and cidchar sections" do
      let(:map) do
        PDF::Reader::CMap.from_string(<<-CMAP)
          1 begincodespacerange
          <0000> <FFFF>
          endcodespacerange
          2 begincidrange
          <0020> <007E> 231
          <8140> <FFFF> 633
          endcidrange
          1 begincidchar
          <0041> 1000
          endcidchar
        CMAP
      end

      it "maps codes in a cidrange" do
        expect(map.cid(0x20)).to eq(231)
        expect(map.cid(0x7E)).to eq(325)
        expect(map.cid(0xFFFF)).to eq(633 + 0xFFFF - 0x8140)
      end

      it "prefers a cidchar over a cidrange" do
        expect(map.cid(0x41)).to eq(1000)
      end

      it "returns nil for codes the CMap doesn't map" do
        expect(map.cid(0x1F)).to be_nil
        expect(map.cid(0x7F)).to be_nil
      end
    end

    context "with Identity-H" do
      let(:map) { PDF::Reader::CMap.predefined(:"Identity-H") }

      it "maps each code to the same CID" do
        expect(map.cid(0x3042)).to eq(0x3042)
      end
    end

    context "with no predefined CMap name, as for a Type0 font with no Encoding" do
      let(:map) { PDF::Reader::CMap.predefined(nil) }

      it "maps each code to the same CID" do
        expect(map.cid(0x3042)).to eq(0x3042)
      end
    end

    context "with a predefined Unicode CMap like UniJIS-UCS2-H" do
      let(:map) { PDF::Reader::CMap.predefined(:"UniJIS-UCS2-H") }

      it "returns nil, as UTF-16 codes aren't CIDs" do
        expect(map.cid(0x8ACB)).to be_nil
      end
    end

    context "with 90ms-RKSJ-H, a predefined CMap that uses Shift-JIS codes" do
      let(:map) { PDF::Reader::CMap.predefined(:"90ms-RKSJ-H") }

      it "returns nil, as we don't ship its CID mappings" do
        # Read as a CID, 0x4865 ("He") would be 蓺 in Adobe-Japan1
        expect(map.cid(0x4865)).to be_nil
      end
    end
  end

  describe ".predefined" do
    it "returns nil for a name that isn't a predefined CMap, as we can't know its codes" do
      expect(PDF::Reader::CMap.predefined(:"Foo-H")).to be_nil
    end
  end
end
