RSpec.describe ZammadApiClient, type: :service do
  stub_env_with ZAMMAD_API_TOKEN: "abcd1234efgh"

  describe ".create_ticket" do
    context "fonctionne correctement" do
      it "retourne des infos sur le ticket créé" do
        stub_request(:post, "https://zammad10.ethibox.fr/api/v1/tickets")
          .with(headers: { Authorization: "Token token=abcd1234efgh" })
          .to_return(
            status: 201,
            headers: { "Content-Type": "application/json" },
            body: <<~JSON
              {
                "id": 1123,
                "customer_id": 445,
                "number": "2204",
                "title": "J’ai besoin d’aide"
              }
            JSON
          )
        result = described_class.create_ticket(
          sender_role: :usager,
          subject: "J’ai besoin d’aide",
          customer_id: "445",
          body: "Je ne sais plus comment annuler mon RDV\nmerci!"
        )
        expect(result).to be_a ZammadApiClient::Ticket
        expect(result.id).to eq 1123
        expect(result.customer_id).to eq 445
      end
    end

    context "erreur 403" do
      it "lève une erreur" do
        stub_request(:post, "https://zammad10.ethibox.fr/api/v1/tickets")
          .with(headers: { Authorization: "Token token=abcd1234efgh" })
          .to_return(
            status: 403,
            headers: { "Content-Type": "application/json" },
            body: %({ "error": "unauthorized" })
          )
        expect do
          described_class.create_ticket(
            sender_role: :usager,
            subject: "J’ai besoin d’aide",
            customer_id: "445",
            body: "Je ne sais plus comment annuler mon RDV\nmerci!"
          )
        end.to raise_error Faraday::Error
      end
    end
  end

  describe ".upsert_customer" do
    context "quand aucun user n'existe avec cet e-mail" do
      before do
        stub_request(:get, "https://zammad10.ethibox.fr/api/v1/users/search")
          .with(query: hash_including({}))
          .to_return(status: 200, headers: { "Content-Type": "application/json" }, body: "[]")
      end

      it "déclenche une création" do
        creation = stub_request(:post, "https://zammad10.ethibox.fr/api/v1/users")
          .with(body: hash_including({ email: "jean@example.com", "firstname" => "Jean", "roles" => ["Customer"] }))
          .to_return(status: 201, headers: { "Content-Type": "application/json" }, body: %({ "id": 445 }))

        customer = ZammadCustomer.new(email: "jean@example.com", "firstname" => "Jean")
        described_class.upsert_customer(customer)

        expect(creation).to have_been_requested
      end
    end

    context "quand un user existe déjà avec cet e-mail" do
      before do
        stub_request(:get, "https://zammad10.ethibox.fr/api/v1/users/search")
          .with(query: hash_including({}))
          .to_return(
            status: 200,
            headers: { "Content-Type": "application/json" },
            body: %([{ "id": 445, "email": "jean@example.com", "firstname": "Jeannot" }])
          )
      end

      it "déclenche un update" do
        update = stub_request(:put, "https://zammad10.ethibox.fr/api/v1/users/445")
          .with(body: hash_including({ "email" => "jean@example.com", "firstname" => "Jean" }))
          .to_return(status: 200, headers: { "Content-Type": "application/json" }, body: %({ "id": 445 }))

        customer = ZammadCustomer.new(email: "jean@example.com", "firstname" => "Jean")
        described_class.upsert_customer(customer)

        expect(update).to have_been_requested
      end
    end

    context "quand le user existant est un agent ou un admin de Zammad" do
      before do
        stub_request(:get, "https://zammad10.ethibox.fr/api/v1/users/search")
          .with(query: hash_including({}))
          .to_return(
            status: 200,
            headers: { "Content-Type": "application/json" },
            body: %([{ "id": 445, "email": "jean@example.com", "firstname": "Jeannot", "role_ids": [2, 3] }])
          )
      end

      it "renvoie ce user sans tenter de le modifier ni d'en créer un autre" do
        customer = ZammadCustomer.new(email: "jean@example.com", "firstname" => "Jean")

        expect(described_class.upsert_customer(customer)).to include("id" => 445)
        expect(a_request(:put, "https://zammad10.ethibox.fr/api/v1/users/445")).not_to have_been_made
        expect(a_request(:post, "https://zammad10.ethibox.fr/api/v1/users")).not_to have_been_made
      end
    end
  end
end
