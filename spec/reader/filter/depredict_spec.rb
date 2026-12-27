# typed: false
# coding: utf-8

describe PDF::Reader::Filter::Depredict do
  describe "#filter" do
    let(:result) { PDF::Reader::Filter::Depredict.new(options).filter(data) }

    context "no change (Predictor: 0,1)" do
      let(:options) { { Predictor: 0 } }
      let(:data) { "123" }

      it "returns the input unmodified" do
        expect(result).to eql(data)
      end
    end

    context "tiff (Predictor: 2)" do

      context "with BitsPerComponent other than 8" do
        let(:options) { { Predictor: 2, BitsPerComponent: 7, Colors: 3, Columns: 3} }
        let(:data) { "123" }

        it "raises an error" do
          expect {
            result
          }.to raise_error(
            PDF::Reader::UnsupportedFeatureError,
            "TIFF predictor onlys supports 8 Bits Per Component"
          )
        end
      end

      context "with missing Colors" do
        let(:options) { { Predictor: 2, BitsPerComponent: 8, Columns: 3 } }
        let(:data) { [10, 5, 251, 20, 1, 1].pack("C*") }

        it "uses the default of 1" do
          expect(result).to eql([10, 15, 10, 20, 21, 22].pack("C*"))
        end
      end

      context "with missing Columns" do
        let(:options) { { Predictor: 2, BitsPerComponent: 8, Colors: 3 } }
        let(:data) { [10, 20, 30, 5, 5, 5].pack("C*") }

        it "uses the default of 1" do
          expect(result).to eql([10, 20, 30, 5, 5, 5].pack("C*"))
        end
      end

      context "with zero Columns" do
        let(:options) { { Predictor: 2, BitsPerComponent: 8, Colors: 1, Columns: 0} }
        let(:data) { "123" }

        it "raises an error instead of looping forever" do
          expect { result }.to raise_error(PDF::Reader::MalformedPDFError)
        end
      end

      context "with zero Colors" do
        let(:options) { { Predictor: 2, BitsPerComponent: 8, Colors: 0, Columns: 3} }
        let(:data) { "123" }

        it "raises an error instead of looping forever" do
          expect { result }.to raise_error(PDF::Reader::MalformedPDFError)
        end
      end

      context "with valid inputs" do
        let(:options) { { Predictor: 2, BitsPerComponent: 8, Colors: 3, Columns: 3} }
        let(:data) { "\n\x14\x1E\x05\x05\n\xF6\xFB\xFB" }

        it "decodes the data" do
          expect(result).to eql("\n\x14\x1E\x0F\x19(\x05\x14#")
        end
      end
    end

    context "invalid (Predictor: 3,4,5,6,7,8,9)" do
      let(:options) { { Predictor: 3 } }
      let(:data) { "123" }

      it "raises an error" do
        expect { result }.to raise_error(
          PDF::Reader::MalformedPDFError,
          "Unrecognised predictor value (3)"
        )
      end
    end

    context "png (Predictor: 10,11,12,13,14,15)" do

      context "with missing Colors and Columns" do
        let(:options) { { Predictor: 12 } }
        let(:data) { [0, 10, 2, 5, 2, 251].pack("C*") }

        it "uses the default of 1" do
          expect(result).to eql([10, 15, 10].pack("C*"))
        end
      end

      context "with input that has one row for each filter type" do
        let(:options) { { Predictor: 12,Colors: 3, Columns: 3 } }
        let(:data) { [
          0, 10, 20, 30, 20, 40, 60, 30, 60, 90,    # filter 0
          1, 15, 25, 35, 251, 5, 15, 251, 236, 226, # filter 1
          2, 10, 0, 0, 0, 10, 246, 0, 10, 246,      # filter 2
          3, 8, 18, 23, 5, 15, 20, 8, 25, 45,       # filter 3
          4, 5, 5, 5, 5, 10, 10, 10, 20, 20,        # filter 4
        ].pack("C*") }

        it "decodes correctly" do
          expect(result).to eql([
            10, 20, 30, 20, 40, 60, 30, 60, 90,
            15, 25, 35, 10, 30, 50, 5, 10, 20,
            25, 25, 35, 10, 40, 40, 5, 20, 10,
            20, 30, 40, 20, 50, 60, 20, 60, 80,
            25, 35, 45, 30, 60, 70, 40, 80, 100,
          ].pack("C*"))
        end
      end

      context "with 1 bit per pixel and a width that isn't a multiple of 8" do
        # 12 pixels pack into 2 bytes per row, with 4 bits of padding. Pixels
        # are smaller than a byte, so "left" is the previous byte
        let(:options) { { Predictor: 15, Colors: 1, BitsPerComponent: 1, Columns: 12 } }
        let(:data) { [
          1, 178, 174, # filter 1
          2, 155, 48,  # filter 2
          3, 202, 224, # filter 3
          4, 76, 20,   # filter 4
          0, 129, 16,  # filter 0
        ].pack("C*") }

        it "decodes correctly" do
          expect(result).to eql([
            0xB2, 0x60,
            0x4D, 0x90,
            0xF0, 0xA0,
            0x3C, 0x50,
            0x81, 0x10,
          ].pack("C*"))
        end
      end

      context "with input that has one an invalid filter type" do
        let(:options) { { Predictor: 12,Colors: 3, Columns: 3 } }
        let(:data) { [
          5, 10, 20, 30, 20, 40, 60, 30, 60, 90,    # filter 5
        ].pack("C*") }

        it "raises an error" do
          expect { result }.to raise_error(
            PDF::Reader::MalformedPDFError,
            "Invalid filter algorithm 5"
          )
        end
      end

      context "with negative Columns" do
        let(:options) { { Predictor: 12, Colors: 1, Columns: -2 } }
        let(:data) { [0, 10, 20].pack("C*") }

        it "raises an error" do
          expect { result }.to raise_error(PDF::Reader::MalformedPDFError)
        end
      end

      context "with a large stream" do
        # 400k scanlines shaped like the xref stream in
        # https://github.com/yob/pdf-reader/issues/614. The old
        # implementation needed minutes here; linear time is seconds.
        let(:options) { { Predictor: 12, Columns: 7 } }
        let(:rows) { 400_000 }
        let(:data) {
          ("\x02".b + "\x00".b * 7) * rows
        }
        it "depredicts every row in linear time" do
          Timeout::timeout(60) do
            expect(result).to eql("\x00".b * 7 * rows)
          end
        end
      end
    end
  end
end
