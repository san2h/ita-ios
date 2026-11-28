// Perguntas copiadas de QuizItacare.jsx (web). Revisar fatos com a equipe antes de divulgar.
import Foundation

struct QuizQuestion: Equatable {
    let text: String
    let options: [String]
    let answer: Int
}

enum QuizBank {
    static let turista: [QuizQuestion] = [
        QuizQuestion(text: "Qual é a praia mais famosa de Itacaré?", options: ["Praia da Tiririca", "Praia de Copacabana", "Praia do Forte", "Praia de Ipanema", "Praia de Porto Seguro"], answer: 0),
        QuizQuestion(text: "Em qual estado brasileiro fica Itacaré?", options: ["São Paulo", "Rio de Janeiro", "Bahia", "Ceará", "Pernambuco"], answer: 2),
        QuizQuestion(text: "Itacaré é conhecida por qual esporte aquático?", options: ["Vela", "Surf", "Polo Aquático", "Nado Sincronizado", "Jet Ski"], answer: 1),
        QuizQuestion(text: "Qual bioma predomina na região de Itacaré?", options: ["Cerrado", "Caatinga", "Mata Atlântica", "Amazônia", "Pantanal"], answer: 2),
        QuizQuestion(text: "Itacaré fica no litoral...", options: ["Norte da Bahia", "Sul da Bahia", "Centro da Bahia", "Oeste da Bahia", "Recôncavo Baiano"], answer: 1),
        QuizQuestion(text: "Qual é uma trilha famosa em Itacaré?", options: ["Trilha Inca", "Trilha das Quatro Praias", "Trilha de Machu Picchu", "Trilha Bonita", "Trilha do Sol"], answer: 1),
        QuizQuestion(text: "Que tipo de cacau é cultivado na região?", options: ["Cacau Fino", "Cacau Amazônico", "Cacau Cabruca", "Cacau do Cerrado", "Cacau Imperial"], answer: 2),
        QuizQuestion(text: "Qual rio passa por Itacaré?", options: ["Rio São Francisco", "Rio de Contas", "Rio Jequitinhonha", "Rio Doce", "Rio Paraguaçu"], answer: 1),
        QuizQuestion(text: "Itacaré pertence a qual microrregião?", options: ["Costa do Cacau", "Costa do Sauípe", "Costa do Dendê", "Costa dos Coqueiros", "Costa Dourada"], answer: 0),
        QuizQuestion(text: "Qual comida típica é famosa na região?", options: ["Acarajé", "Pão de queijo", "Churrasco", "Açaí", "Cuscuz paulista"], answer: 0),
    ]
    static let morador: [QuizQuestion] = [
        QuizQuestion(text: "Qual cachoeira fica próxima a Itacaré?", options: ["Cachoeira do Tijuípe", "Cachoeira do Iguaçu", "Cachoeira da Fumaça", "Cachoeira do Tabuleiro", "Cachoeira Paulo Afonso"], answer: 0),
        QuizQuestion(text: "Ponta do Xaréu fica em qual praia?", options: ["Tiririca", "Concha", "Engenhoca", "Resende", "Jeribucaçu"], answer: 1),
        QuizQuestion(text: "Qual é a praia mais tranquila de Itacaré?", options: ["Tiririca", "Prainha", "Praia da Concha", "Engenhoca", "São José"], answer: 2),
        QuizQuestion(text: "O que significa \"Itacaré\" em Tupi?", options: ["Pedra do Mar", "Pedra Bonita", "Rio Grande", "Terra Sagrada", "Monte Verde"], answer: 0),
        QuizQuestion(text: "Qual é a população aproximada de Itacaré?", options: ["10 mil", "15 mil", "28 mil", "50 mil", "100 mil"], answer: 2),
        QuizQuestion(text: "Em que ano Itacaré foi fundada?", options: ["1532", "1718", "1931", "1856", "1610"], answer: 1),
        QuizQuestion(text: "Qual animal marinho é comum na costa?", options: ["Baleia Jubarte", "Orca", "Golfinho Rosa", "Tubarão Branco", "Morsa"], answer: 0),
        QuizQuestion(text: "Qual praia é melhor para surf avançado?", options: ["Concha", "Tiririca", "Resende", "Itacarezinho", "São José"], answer: 1),
        QuizQuestion(text: "Qual produto é o principal cultivo da região?", options: ["Café", "Soja", "Cacau", "Cana", "Algodão"], answer: 2),
        QuizQuestion(text: "O mangue de Itacaré é importante por quê?", options: ["Turismo", "Biodiversidade", "Pesca industrial", "Energia solar", "Mineração"], answer: 1),
        QuizQuestion(text: "Qual tipo de embarcação é tradicional?", options: ["Canoa", "Iate", "Jet ski", "Lancha", "Navio"], answer: 0),
        QuizQuestion(text: "Qual é a principal festa popular?", options: ["Carnaval", "São João", "Réveillon", "Festa do Cacau", "Festa Junina"], answer: 1),
        QuizQuestion(text: "Itacaré está a quantos km de Ilhéus?", options: ["30km", "65km", "120km", "200km", "15km"], answer: 1),
        QuizQuestion(text: "Qual estrada conecta Itacaré a Ilhéus?", options: ["BR-101", "BA-001", "BR-116", "BA-262", "BR-324"], answer: 1),
        QuizQuestion(text: "O que é a \"Estrada Parque\"?", options: ["Rodovia ecológica BA-001", "Parque municipal", "Trilha urbana", "Ciclovia", "Estrada de ferro"], answer: 0),
    ]
    static let local: [QuizQuestion] = [
        QuizQuestion(text: "Qual praia exige travessia de rio?", options: ["Jeribucaçu", "Tiririca", "Concha", "Resende", "Costa"], answer: 0),
        QuizQuestion(text: "Quantas praias tem a Trilha das 4 Praias?", options: ["3", "4", "5", "6", "2"], answer: 1),
        QuizQuestion(text: "Qual restaurante é famoso pelo prato de moqueca?", options: ["Restaurante do Porto", "Dedo de Moça", "Mar e Mel", "Boca de Forno", "Casa Sapucaia"], answer: 2),
        QuizQuestion(text: "A Prainha é acessível por...", options: ["Barco apenas", "Trilha curta", "Carro 4x4", "Helicóptero", "Teleférico"], answer: 1),
        QuizQuestion(text: "Qual ONG atua na preservação em Itacaré?", options: ["Instituto Floresta Viva", "WWF", "Greenpeace", "SOS Mata", "Instituto Terra"], answer: 0),
        QuizQuestion(text: "O cacau cabruca é cultivado sob...", options: ["Sol pleno", "Sombra da mata", "Estufas", "Irrigação", "Hidroponia"], answer: 1),
        QuizQuestion(text: "Qual é a maré ideal para surf na Tiririca?", options: ["Maré baixa enchendo", "Maré alta", "Maré seca", "Qualquer maré", "Maré de sizígia"], answer: 0),
        QuizQuestion(text: "A Praia do Resende é conhecida por...", options: ["Ondas tubulares", "Águas calmas", "Piscinas naturais", "Corais", "Falésias"], answer: 2),
        QuizQuestion(text: "Qual é o prato típico \"dendê\"?", options: ["Moqueca de peixe", "Feijoada", "Acarajé", "Vatapá", "Todas acima"], answer: 0),
        QuizQuestion(text: "Quantas cachoeiras existem na região?", options: ["Mais de 20", "5", "10", "3", "50"], answer: 0),
    ]
}
